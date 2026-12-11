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

describe BlockedIp, type: :model do
  let(:redis) { instance_double(Redis, zadd: true, zrem: true) }

  before do
    allow(Rack::Attack.cache).to receive(:store).and_return(redis)
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:ip) }

    context 'with valid IPv4 addresses' do
      it 'accepts a full IPv4 address' do
        expect(BlockedIp.new(ip: '123.123.123.123')).to be_valid
      end

      it 'accepts an IPv4 prefix' do
        expect(BlockedIp.new(ip: '123.123')).to be_valid
      end
    end

    context 'with valid IPv6 addresses' do
      it 'accepts ::1' do
        expect(BlockedIp.new(ip: '::1')).to be_valid
      end
    end

    context 'with invalid addresses' do
      it 'rejects a non-IP string' do
        expect(BlockedIp.new(ip: 'not-an-ip')).not_to be_valid
      end

      it 'rejects an out-of-range octet' do
        expect(BlockedIp.new(ip: '999.123.123.123')).not_to be_valid
      end
    end
  end
end
