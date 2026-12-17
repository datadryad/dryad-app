###############################################
# Rack-Attack configuration for rate limiting
###############################################

# Cache config
# ------------------
Rack::Attack.cache.store = Redis.new(url: APP_CONFIG[:cache][:rack_attack_url], ssl: !Rails.env.development?) unless Rails.env.test?

# Exemptions
# ------------------

# IPs to allow outright
Rack::Attack.safelist_ip('127.0.0.1')
Rack::Attack.safelist_ip('::1')
Rack::Attack.safelist_ip('217.123.8.63') # Markus Englund, research on data fabrication
Rack::Attack.safelist_ip('89.167.84.16') # Markus Englund, research on data fabrication
Rack::Attack.safelist_ip('130.14.25.148') # NCBI LinkOut integrity checker
Rack::Attack.safelist_ip('130.14.254.25') # NCBI LinkOut integrity checker
Rack::Attack.safelist_ip('130.14.254.26') # NCBI LinkOut integrity checker
Rack::Attack.safelist_ip('131.130.80.0/24') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.40.0/24') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.42.0/23') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.49.0/24') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.60.0/24') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.62.128/25') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('77.80.68.0/22') # Dunja Dragojevic, research on multiple sequence alignment files
Rack::Attack.safelist_ip('131.130.108.0/22') # Dunja Dragojevic, research on multiple sequence alignment files

def start_w_wo_stash?(path, path_match)
  path.start_with?(path_match, "/stash#{path_match}")
end

# Blocks
# -------------------

# IPs to block outright
# Rack::Attack.blocklist_ip("17.31.15.82")

def is_ip_blocked?(req)
  ips = Rack::Attack.cache.store.zrange(BlockedIp::REDIS_KEY, 0 , -1)
  ips.any?{|ip| req.ip.starts_with?(ip)}
end

def get_user_id(req)
  # 1. for web app requests
  if (session_user_id = req.session[:user_id])
    return session_user_id
  end

  # 2. For API requests using Bearer tokens
  if (auth_header = req.get_header("HTTP_AUTHORIZATION"))&.start_with?("Bearer ")
    token = auth_header.delete_prefix("Bearer ").strip
    dt = Doorkeeper::AccessToken.by_token(token)
    return dt&.resource_owner_id || dt&.application&.owner&.id
  end

  nil
end

# return true for both API and web downloads
# Web: /downloads
# API: /api/v2/version/:id/download, /api/v2/dataset/:doi/download, /api/v2/file/:id/download
def is_download_path?(req)
  start_w_wo_stash?(req.path, '/downloads') || req.path.match(/api.*(version|dataset|file).*download/)
end

Rack::Attack.blocklisted_responder = lambda do |request|
  if request.env['rack.attack.matched'] == 'malicious_users'
    [
      429,
      { 'Content-Type' => 'application/json' },
      [{ error: 'This new account is not yet able to download data. Downloads will be enabled within 3 weeks after account creation.' }.to_json]
    ]
  else
    [403, { 'Content-Type' => 'text/plain' }, ['Forbidden']]
  end
end

# Block for a month any user that is manually blocked
Rack::Attack.blocklist('malicious_users') do |req|
  ids = Rack::Attack.cache.store.zrange(StashEngine::User::REDIS_USERS_KEY, 0 , -1)
  user_id = get_user_id(req)

  if ids.include?(user_id.to_s) && is_download_path?(req)
    Rack::Attack::Fail2Ban.filter("fail2ban_malicious_user_#{user_id}", maxretry: 1, findtime: 1.day, bantime: 1.month) do
      true
    end
  end
end

# Set a long block period for any client that is explicitly looking for security holes,
# or crawling every link they can find with no regard to our servers
Rack::Attack.blocklist('malicious_clients') do |req|
  Rack::Attack::Fail2Ban.filter("fail2ban_malicious_#{req.ip}", maxretry: 1, findtime: 1.day, bantime: 1.month) do
    CGI.unescape(req.query_string) =~ %r{/etc/passwd} ||
      req.path.include?('/etc/passwd') ||
      req.path.include?('wp-admin') ||
      req.path.include?('wp-login') ||
      req.path.include?('wp-json') ||
      req.path.include?('wordpress') ||
      req.path.include?('api/v2/cmdb/') ||
      (is_ip_blocked?(req) && is_download_path?(req)) ||
      (req.ip.start_with?('43.1') && req.path.start_with?('/search')) ||
      (req.ip.start_with?('74.7')) ||
      (req.ip.start_with?('47.79') && req.path.start_with?('/api/v2/search')) ||
      /\S+\.php/.match?(req.path)
  end
end

# Block repeated helpdesk form submissions
# After ten submissions block the IP for 2 weeks
Rack::Attack.blocklist('helpdesk_form_limit') do |req|
  Rack::Attack::Allow2Ban.filter(req.ip, maxretry: 10, findtime: 1.day, bantime: 2.weeks) do
    req.path.start_with?('/helpdesk') && req.post?
  end
end

# Set a long block period for any client that access (honey)pot pages
Rack::Attack.blocklist('allow2ban_honeypot') do |req|
  Rack::Attack::Allow2Ban.filter(req.ip, maxretry: 2, findtime: 1.day, bantime: 1.month) do
    req.path.include?('/pots')
  end
end

# Block repeated malicious content type checks
# After 2 requests, block all requests from that IP for 1 day.
Rack::Attack.blocklist('malicious_content_type') do |req|
  Rack::Attack::Allow2Ban.filter(req.ip, maxretry: 2, findtime: 1.day, bantime: 1.day) do
    (req.env["HTTP_ACCEPT"].present? && req.env["HTTP_ACCEPT"].include?('$')) ||
      (req.content_type.present? && req.content_type.include?('$'))
  end
end

# Throttling
# -------------------

# Throttling allows no more than `limit` requests per `period`
# Each throttle takes a block that returns a "discriminator" for the user and type of call.
# Rack-attack counts the requests for each discriminator within the period and manages the
# throttle notifications.
#
# Each throttle is independent, so it is possible for a single request to be counted in multiple
# discriminators.

# Baseline throttle all requests by IP
# But don't return anything for /assets, which are just part of each page and should not be tracked.
# Also, don't throttle AWS presign requests for upload chunks that will be sent to S3 for files
Rack::Attack.throttle('all_requests_by_IP', limit: APP_CONFIG[:rate_limit][:all_requests], period: 1.minute) do |req|
  req.ip unless req.path.start_with?('/assets') ||
    req.path.match(%r{^/stash/[a-z]+_file/presign_upload/\d+}) ||
    req.path.match(%r{^/[a-z]+_file/presign_upload/\d+}) ||
    start_w_wo_stash?(req.path, '/data_file/preview_check') ||
    req.path.match(%r{^/resource_fee_calculator/\d+}) ||
    req.path.match(%r{^/resources/\d+/dpc_status}) ||
    req.path.match(%r{^/resources/\d+/generate_files}) ||
    req.path.match(%r{^/resources/\d+/aff_check}) ||
    req.path.match(%r{^/resources/\d+/dupe_check}) ||
    req.path.match(%r{^/payments/check/\d+}) ||
    req.path.match(%r{/.*/autocomplete.*}) ||
    (req.patch? && req.path.match(%{^/stash_datacite/.*}))
end

# File download throttling
# We don't want a user to simply download everything in Dryad. That costs us too much in bandwidth charges!
Rack::Attack.throttle('downloads_file_by_subnet', limit: APP_CONFIG[:rate_limit][:file_downloads_by_subnet_per_hour], period: 1.hour) do |req|
  next unless req.get?

  if is_download_path?(req)
    "_#{req.ip.to_s.split('.').first(2).join('.')}"
  end
end

Rack::Attack.throttle('downloads_same_file_per_ip', limit: APP_CONFIG[:rate_limit][:file_downloads_same_id_per_ip_per_hour], period: 1.hour) do |req|
  next unless req.get?

  if (match = req.path.match(%r{\A/downloads/file_stream/([^/]+)}))
    "#{req.ip}_#{match[1]}"
  elsif (match = req.path.match(%r{\A/api/v2/files/([^/]+)/download}))
    "#{req.ip}_#{match[1]}"
  end
end

Rack::Attack.throttle('downloads_same_file_per_user', limit: APP_CONFIG[:rate_limit][:file_downloads_same_id_per_ip_per_hour], period: 1.hour) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  next unless user_id

  if (match = req.path.match(%r{\A/downloads/file_stream/([^/]+)}))
    "#{user_id}_#{match[1]}"
  elsif (match = req.path.match(%r{\A/api/v2/files/([^/]+)/download}))
    "#{user_id}_#{match[1]}"
  end
end

Rack::Attack.throttle('file_downloads_per_hour', limit: APP_CONFIG[:rate_limit][:file_downloads_per_hour], period: 1.hour) do |req|
  "file_download_hour_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

Rack::Attack.throttle('file_downloads_per_hour_per_user', limit: APP_CONFIG[:rate_limit][:file_downloads_per_hour], period: 1.hour) do |req|
  user_id = get_user_id(req)
  next unless user_id

  "file_download_hour_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

Rack::Attack.throttle('file_downloads_per_day', limit: APP_CONFIG[:rate_limit][:file_downloads_per_day], period: 1.day) do |req|
  "file_download_per_day_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

Rack::Attack.throttle('file_downloads_per_day_per_user', limit: APP_CONFIG[:rate_limit][:file_downloads_per_day], period: 1.day) do |req|
  user_id = get_user_id(req)
  next unless user_id

  "file_download_per_day_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

Rack::Attack.throttle('file_downloads_per_month', limit: APP_CONFIG[:rate_limit][:file_downloads_per_month], period: 30.days) do |req|
  "file_download_per_month_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

Rack::Attack.throttle('file_downloads_per_month_per_user', limit: APP_CONFIG[:rate_limit][:file_downloads_per_month], period: 30.days) do |req|
  user_id = get_user_id(req)
  next unless user_id

  "file_download_per_month_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/file_stream') ||
    req.path.match(/api.*files.*download/)
end

# Zip downloads have a much lower limit than other requests,
# since it is expensive to asemble the zip files.
Rack::Attack.throttle('downloads_zip_by_subnet', limit: APP_CONFIG[:rate_limit][:zip_downloads_by_subnet_per_hour], period: 1.hour) do |req|
  next unless start_w_wo_stash?(req.path, '/downloads/zip_assembly_info')

  "_#{req.ip.to_s.split('.').first(2).join('.')}"
end

Rack::Attack.throttle('downloads_same_zip_per_ip', limit: APP_CONFIG[:rate_limit][:zip_downloads_same_id_per_ip_per_hour], period: 1.hour) do |req|
  next unless req.get?

  if (match = req.path.match(%r{\A/downloads/(?:zip_assembly_info|download_resource)/([^/]+)}))
    "#{req.ip}_#{match[1]}"
  elsif (match = req.path.match(%r{\A/api/v2/(?:versions|datasets)/([^/]+)/download}))
    "#{req.ip}_#{match[1]}"
  end
end

Rack::Attack.throttle('downloads_same_zip_per_user', limit: APP_CONFIG[:rate_limit][:zip_downloads_same_id_per_ip_per_hour], period: 1.hour) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  next unless user_id

  if (match = req.path.match(%r{\A/downloads/(?:zip_assembly_info|download_resource)/([^/]+)}))
    "#{user_id}_#{match[1]}"
  elsif (match = req.path.match(%r{\A/api/v2/(?:versions|datasets)/([^/]+)/download}))
    "#{user_id}_#{match[1]}"
  end
end

Rack::Attack.throttle('zip_downloads_per_hour', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_hour], period: 1.hour) do |req|
  "zip_download_per_hour_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

Rack::Attack.throttle('zip_downloads_per_hour_per_user', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_hour], period: 1.hour) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  next unless user_id

  "zip_download_per_hour_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

Rack::Attack.throttle('zip_downloads_per_day', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_day], period: 1.day) do |req|
  "zip_download_per_day_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

Rack::Attack.throttle('zip_downloads_per_day_per_user', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_day], period: 1.day) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  next unless user_id

  "zip_download_per_day_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

Rack::Attack.throttle('zip_downloads_per_month', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_month], period: 30.days) do |req|
  "zip_download_per_month_#{req.ip}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

Rack::Attack.throttle('zip_downloads_per_month_per_user', limit: APP_CONFIG[:rate_limit][:zip_downloads_per_month], period: 30.days) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  next unless user_id

  "zip_download_per_month_#{user_id}" if start_w_wo_stash?(req.path, '/downloads/download_resource') ||
    start_w_wo_stash?(req.path, '/downloads/zip_assembly_info') ||
    req.path.match(/api.*(version|dataset).*download/)
end

# Registered API users get preferential treatment over anonymous users. Assume API users have
# a valid auth code. If the auth data is bad, it will be caught and blocked by the API controllers.
Rack::Attack.throttle('API_requests_by_registered_users', limit: APP_CONFIG[:rate_limit][:api_requests_auth], period: 1.minute) do |req|
  "api-user-#{req.ip}" if req.path.start_with?('/api') && req.has_header?('HTTP_AUTHORIZATION')
end

Rack::Attack.throttle('API_requests_by_registered_users_per_user', limit: APP_CONFIG[:rate_limit][:api_requests_auth], period: 1.minute) do |req|
  next unless req.get?

  user_id = get_user_id(req)
  "api-user-#{user_id}" if user_id && req.path.start_with?('/api') && req.has_header?('HTTP_AUTHORIZATION')
end

Rack::Attack.throttle('API_requests_by_anonymous_users', limit: APP_CONFIG[:rate_limit][:api_requests_anon], period: 1.minute) do |req|
  "anon-api-user-#{req.ip}" if req.path.start_with?('/api') && !req.has_header?('HTTP_AUTHORIZATION')
end

Rack::Attack.throttle('v1_resource_requests', limit: APP_CONFIG[:rate_limit][:api_requests_v1], period: 1.minute) do |req|
  "v1-api-user-#{req.ip}" if req.path.start_with?('/resource')
end

# When a client is throttled, return useful information in the response
Rack::Attack.throttled_responder = lambda do |req|
  match_data = req.env['rack.attack.match_data']
  now        = match_data[:epoch_time]

  headers = {
    'RateLimit-Limit'     => match_data[:limit].to_s,
    'RateLimit-Remaining' => '0',
    'RateLimit-Reset'     => (now + (match_data[:period] - now % match_data[:period])).to_s
  }

  [429, headers, ["Request rejected due to rate limits.\n"]]
end

# Log the blocked requests
ActiveSupport::Notifications.subscribe(/rack_attack/) do |name, _start, _finish, _request_id, payload|
  req = payload[:request]
  Rails.logger.info "[Rack::Attack][Blocked] name: #{name}, rule: #{req.env['rack.attack.matched']} remote_ip: #{req.ip}, " \
    "path: #{req.path}, agent: #{req.user_agent}"
end
