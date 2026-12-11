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
FactoryBot.define do
  factory :blocked_ip do
    ip { 'MyString' }
    reason { 'MyString' }
    enabled { true }
  end
end
