# == Schema Information
#
# Table name: payment_configurations
#
#  id                     :bigint           not null, primary key
#  covers_ldf             :boolean
#  ldf_limit              :integer
#  ldf_limit_notification :text(65535)
#  partner_type           :string(191)
#  payment_plan           :integer
#  submitter_contact      :text(65535)
#  yearly_ldf_limit       :integer
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  partner_id             :string(191)
#
# Indexes
#
#  index_payment_configurations_on_partner_id_and_partner_type  (partner_id,partner_type)
#

# NOTE: ldf_limit stores the tier number and not an actual limit size
class PaymentConfiguration < ApplicationRecord
  has_paper_trail
  validate :email_array
  validates :submitter_contact, format: { with: EMAIL_REGEX, message: '%{value} is not a valid email address' }, allow_blank: true

  belongs_to :partner, polymorphic: true, optional: true

  enum :payment_plan, { SUBSCRIPTION: 1, PREPAID: 2, DEFERRED: 3, TIERED: 4, '2025': 5 }
  before_save :reset_limit
  before_validation :notification_json

  scope :covering_dpc, -> { where.not(payment_plan: nil) }

  def valid_payer?
    payment_plan.present?
  end

  def ldf_limit_notification
    JSON.parse(super) unless super.blank?
  rescue JSON::ParserError
    super
  end

  def email_array
    ldf_limit_notification&.each do |email|
      errors.add(:ldf_limit_notification, "#{email} is not a valid email address") unless email.match?(EMAIL_REGEX)
    end
  end

  def covers_dpc?
    payment_plan.present?
  end
  alias covers_dpc covers_dpc?

  def payment_commitment
    partner&.commitments&.find_by(year: Date.current.year)
  end

  def covers_ldf?
    commitment = payment_commitment
    return commitment.covers_ldf if commitment.present?

    read_attribute(:covers_ldf)
  end
  alias covers_ldf covers_ldf?

  def ldf_limit
    commitment = payment_commitment
    return commitment.ldf_size_limit if commitment.present?

    read_attribute(:ldf_limit)
  end

  def yearly_ldf_limit
    commitment = payment_commitment
    if commitment.present?
      # unlimited
      return nil if covers_ldf? && commitment.ldf_commitment.to_i.zero?

      return commitment.ldf_commitment.to_i + commitment.ldf_carryover.to_i
    end

    read_attribute(:yearly_ldf_limit)
  end

  private

  def notification_json
    self.ldf_limit_notification = ldf_limit_notification.to_s.split("\n").map(&:strip).to_json unless ldf_limit_notification.blank?
  end

  def reset_limit
    return if covers_ldf

    self.ldf_limit = nil
    self.yearly_ldf_limit = nil
  end
end
