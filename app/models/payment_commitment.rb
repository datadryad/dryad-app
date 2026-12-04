# == Schema Information
#
# Table name: payment_commitments
#
#  id                   :bigint           not null, primary key
#  asf                  :float(24)
#  asf_due              :float(24)
#  asf_prepaid          :float(24)
#  batch                :string(191)
#  commitment_years     :integer
#  consortium_discount  :float(24)
#  covers_ldf           :boolean
#  deleted_at           :datetime
#  dpc_carryover        :integer
#  dpc_commitment       :integer
#  dpc_commitment_price :float(24)
#  dpc_tier             :integer
#  ldf_carryover        :float(24)
#  ldf_commitment       :float(24)
#  ldf_size_limit       :integer
#  payment_plan         :string(191)
#  period_discount      :float(24)
#  prepayment_carryover :float(24)
#  sponsor_type         :string(191)
#  start_date           :date
#  update_notes         :json
#  year                 :integer
#  year_index           :integer
#  created_at           :datetime         not null
#  updated_at           :datetime         not null
#  sponsor_id           :string(191)
#
# Indexes
#
#  index_payment_commitments_on_sponsor_id_and_sponsor_type  (sponsor_id,sponsor_type)
#
class PaymentCommitment < ApplicationRecord
  acts_as_paranoid
  has_paper_trail

  attr_accessor :note

  belongs_to :sponsor, polymorphic: true

  validates :note, presence: { message: 'Describing your changes is required' }
  validates :asf, presence: { message: 'Annual Service Fee is required' }
  validates :year, uniqueness: { scope: :sponsor, conditions: -> { where(deleted_at: nil) }, message: 'Year has already been taken' }
  validates :dpc_tier, inclusion: { in: :available_tiers, message: 'Data Publishing Charge tier is invalid' }

  before_save :set_note

  def available_tiers
    ESTIMATED_DATASETS.map { |a| a[:tier].to_i } + [CUSTOM_ESTIMATED_DATASETS_TIER[:tier]]
  end

  def set_note
    self.update_notes = (update_notes || {}).merge({ Time.current.to_s => note })
  end
end
