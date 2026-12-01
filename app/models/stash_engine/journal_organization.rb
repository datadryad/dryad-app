# == Schema Information
#
# Table name: stash_engine_journal_organizations
#
#  id            :bigint           not null, primary key
#  name          :string(191)
#  contact       :string(191)
#  parent_org_id :integer
#  type          :string(191)
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#
module StashEngine
  class JournalOrganization < ApplicationRecord
    def self.use_relative_model_naming? = true

    self.table_name = 'stash_engine_journal_organizations'
    PAYMENT_PLANS = %w[SUBSCRIPTION PREPAID DEFERRED TIERED 2025].freeze

    validates :name, presence: true
    validates :parent_org_id, exclusion: { in: ->(org) {
      org.orgs_included.map(&:id).reject(&:blank?)
    }, message: 'Sponsored publisher cannot be sponsor' }
    validate :email_array

    has_many :children, class_name: 'JournalOrganization', primary_key: :id, foreign_key: :parent_org_id, inverse_of: :parent_org
    belongs_to :parent_org, class_name: 'JournalOrganization', optional: true, inverse_of: :children
    has_many :journals_sponsored, class_name: 'StashEngine::Journal', foreign_key: :sponsor_id
    has_many :roles, class_name: 'StashEngine::Role', as: :role_object, dependent: :destroy
    has_many :users, through: :roles
    has_one :payment_configuration, as: :partner, dependent: :destroy
    has_many :commitments, class_name: 'PaymentCommitment', as: :sponsor
    has_many :invoices, class_name: 'SponsorInvoice', as: :sponsor
    accepts_nested_attributes_for :payment_configuration, allow_destroy: true, reject_if: :all_blank

    scope :has_children, -> { distinct.joins(:children) }

    # Treat the 'type' column as a string, not a single-inheritance class name
    self.inheritance_column = :_type_disabled

    def contact
      JSON.parse(super) unless super.nil?
    end

    def email_array
      contact&.each do |email|
        errors.add(:contact, "#{email} is not a valid email address") unless email.match?(EMAIL_REGEX)
      end
    end

    # journals sponsored at any level by this org and its children
    def journals_sponsored_deep
      j = journals_sponsored
      orgs_included&.each do |suborg|
        j |= suborg.journals_sponsored
      end
      j
    end

    # All organizations that are part of this organization,
    # at any level of hierarchy
    def orgs_included
      s = [self]
      children&.each do |suborg|
        s |= suborg.orgs_included
      end
      s
    end

    def top_level_org
      o = self
      o = o.parent_org while o.parent_org
      o
    end

    def payment_sponsor
      top_level_org
    end

    def limits_sponsor
      self
    end

    def dpcs_sponsored
      PaymentRecord.where(payment: journals_sponsored_deep).dpc.active
    end

    def payers_sponsored
      journals_sponsored
    end

    def payment_logs
      # lowest level LDF limits should be used
      # limit to logs where this org is the limits_sponsor (journal sponsor)
      SponsoredPaymentLog.joins("inner join stash_engine_journals journal on journal.id = payer_id and payer_type = 'StashEngine::Journal'").where(
        sponsor_id: top_level_org.id, journal: { sponsor_id: id }
      )
    end
  end
end
