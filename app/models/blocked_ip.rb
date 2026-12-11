# == Schema Information
#
# Table name: blocked_ips
#
#  id         :bigint           not null, primary key
#  enabled    :boolean          default(TRUE)
#  ip         :string(191)
#  reason     :string(191)
#  created_at :datetime         not null
#  updated_at :datetime         not null
#
class BlockedIp < ApplicationRecord
  REDIS_KEY = 'dryad:blocked_ips'.freeze
  ALLOWED_IPV6 = ['::1'].freeze

  validates :ip, presence: true, uniqueness: true
  validate :valid_ip_address

  after_commit :sync_redis

  private

  def valid_ip_address
    return if errors[:ip].any?
    return if ALLOWED_IPV6.include?(ip)

    valid_format = ip.match?(/\A(?:\d{1,3}\.){1,3}\d{1,3}\z/)
    valid_octets = ip.split('.').all? { |part| part.to_i.between?(0, 255) }

    errors.add(:ip, 'must be a valid IP or IP prefix (e.g. 123.123, 123.123.123, 123.123.123.123)') unless valid_format && valid_octets
  end

  def sync_redis
    redis = Rack::Attack.cache.store

    if enabled?
      redis.zadd(REDIS_KEY, 0, ip)
    else
      redis.zrem(REDIS_KEY, ip)
    end
  end
end
