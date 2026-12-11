# frozen_string_literal: true

class AddDefaultBlockedIps < ActiveRecord::Migration[8.0]
  def up
    ips_to_block_on_download = [
      '172.31', '64.233', '47.76', '8.210', '207.241', '57.141.16',
      '124.243.154', '23.230.188', '47.128.55', '104.168.127', '192.177.30', '23.230.141', '104.252.188', '9.232.78', '192.177.134', '23.230.11',
      '176.20.192', '23.230.222', '142.252.168', '87.56.2', '23.230.193', '201.25.173', '160.79.106', '195.40.66', '87.56.15', '23.230.61'
    ]
    ips_to_block_on_download.each do |ip|
      BlockedIp.create(ip: ip, reason: 'File blocked IPs')
    end
  end

  def down
    # raise ActiveRecord::IrreversibleMigration
  end
end
