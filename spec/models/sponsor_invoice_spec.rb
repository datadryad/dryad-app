# == Schema Information
#
# Table name: sponsor_invoices
#
#  id           :bigint           not null, primary key
#  amount       :float(24)
#  s3_key       :string(191)
#  sponsor_type :string(191)
#  year         :integer
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  sponsor_id   :string(191)
#
# Indexes
#
#  index_sponsor_invoices_on_sponsor_id_and_sponsor_type  (sponsor_id,sponsor_type)
#
describe SponsorInvoice, type: :model do
  # test "the truth" do
  #   assert true
  # end
end
