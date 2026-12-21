# == Schema Information
#
# Table name: stash_engine_users
#
#  id                           :integer          not null, primary key
#  downloads_blocked            :boolean          default(TRUE)
#  downloads_blocked_changed_at :datetime
#  email                        :text(65535)
#  first_name                   :text(65535)
#  last_login                   :datetime
#  last_name                    :text(65535)
#  migration_token              :string(191)
#  old_dryad_email              :string(191)
#  orcid                        :string(191)
#  tenant_auth_date             :datetime
#  validated                    :boolean          default(FALSE)
#  created_at                   :datetime         not null
#  updated_at                   :datetime         not null
#  affiliation_id               :integer
#  eperson_id                   :integer
#  tenant_id                    :text(65535)
#
# Indexes
#
#  index_stash_engine_users_on_affiliation_id  (affiliation_id)
#  index_stash_engine_users_on_email           (email)
#  index_stash_engine_users_on_orcid           (orcid)
#  index_stash_engine_users_on_tenant_id       (tenant_id)
#
module StashEngine
  class User < ApplicationRecord
    include StashEngine::UserRoles

    REDIS_USERS_KEY = 'dryad:blocked_user_ids'.freeze

    self.table_name = 'stash_engine_users'
    has_many :roles, dependent: :destroy
    has_many :resources, through: :roles, source: :role_object, source_type: 'StashEngine::Resource'
    has_many :journals, through: :roles, source: :role_object, source_type: 'StashEngine::Journal'
    has_many :journal_organizations, through: :roles, source: :role_object, source_type: 'StashEngine::JournalOrganization'
    has_many :funders, through: :roles, source: :role_object, source_type: 'StashEngine::Funder'
    has_many :tenants, through: :roles, source: :role_object, source_type: 'StashEngine::Tenant'
    belongs_to :affiliation, class_name: 'StashDatacite::Affiliation', optional: true
    belongs_to :tenant, class_name: 'StashEngine::Tenant', optional: true
    has_many :admin_searches, class_name: 'StashEngine::AdminSearch', dependent: :destroy
    has_many :public_searches, class_name: 'StashEngine::PublicSearch', dependent: :destroy
    has_one :flag, class_name: 'StashEngine::Flag', as: :flaggable, dependent: :destroy
    has_one :email_token, class_name: 'StashEngine::EmailToken', dependent: :destroy
    has_one :api_application,
            class_name: 'Doorkeeper::Application',
            foreign_key: :owner_id,
            dependent: :destroy
    has_many :access_tokens, through: :api_application, class_name: 'Doorkeeper::AccessToken'

    accepts_nested_attributes_for :roles, :flag, allow_destroy: true

    validates :email, format: { with: EMAIL_REGEX, message: '%{value} is not a valid email address' }, allow_blank: true

    after_create :set_download_block_date
    after_commit :sync_download_blocks

    def self.system_user
      find(0)
    end

    def self.from_omniauth_orcid(auth_hash:, emails:)
      return if auth_hash[:uid].blank?

      users = StashEngine::User.where(orcid: auth_hash[:uid])

      # If multiple user accounts respond to this ORCID, merge the accounts
      while users.count > 1
        target_user = users.first
        merging_user = users.second
        target_user.merge_user!(other_user: merging_user)
        merging_user.destroy
        users = StashEngine::User.where(orcid: auth_hash[:uid])
      end

      return users.first.update_user_orcid(orcid: auth_hash[:uid], temp_email: emails.try(:first)) if users.one?

      create_user_with_orcid(auth_hash: auth_hash, temp_email: emails.try(:first))
    end

    def orcid_link
      return "https://sandbox.orcid.org/#{orcid}" if APP_CONFIG.orcid.site == 'https://sandbox.orcid.org/'

      "https://orcid.org/#{orcid}"
    end

    def name
      "#{first_name} #{last_name}".strip
    end

    def name_last_first
      [last_name, first_name].join(', ')
    end

    def proxy_user? = false

    def journals_as_admin
      admin_org_journals = journal_organizations.map(&:journals_sponsored_deep).flatten
      journals | admin_org_journals
    end

    # Merges the other user into this user.  Updates so that this user owns other user's old stuff and has their critical info.
    # Also overwrites some selected fields from this user with other user's info which should be more current.
    # The other_user passed in is generally a newly logged in user that is having any of their new stuff transferred into their existing, old
    # user account. Then they will use that old user account from then on (current user and other things will be switched around on the fly
    # in the controller).
    # rubocop:disable Metrics/AbcSize
    def merge_user!(other_user:, overwrite: true)
      raise ArgumentError, 'Cannot merge System user info' if other_user.id == 0 || id == 0

      # these methods do not invoke callbacks, since not really needed for taking ownership
      CurationActivity.where(user_id: other_user.id).update_all(user_id: id)
      ResourceState.where(user_id: other_user.id).update_all(user_id: id)
      CustomVersion.where(whodunnit: other_user.id).update_all(whodunnit: id)
      ProposedChange.where(user_id: other_user.id).update_all(user_id: id)
      Resource.where(user_id: other_user.id).update_all(user_id: id)
      Resource.where(current_editor_id: other_user.id).update_all(current_editor_id: id)
      Role.where(user_id: other_user.id).each do |r|
        if Role.find_by(user_id: id, role_object: r.role_object, role: r.role)
          r.delete
        else
          r.update(user_id: id)
        end
      end

      other_user.flag&.update(user_id: id)
      other_user.api_application&.update(owner_id: id)
      other_user.admin_searches.update_all(user_id: id)

      if orcid.present? && other_user.orcid.present?
        removed = overwrite ? orcid : other_user.orcid
        kept = overwrite ? other_user.orcid : orcid
        StashEngine::Author.where(author_orcid: removed).update_all(author_orcid: kept)
      end

      # merge in any special things updated in other user and prefer their details if set to overwrite
      return unless overwrite

      out_hash = {}
      %i[first_name last_name email tenant_id last_login orcid].each do |i|
        out_hash[i] = other_user.send(i) unless other_user.send(i).blank?
      end
      update(out_hash)
    end
    # rubocop:enable Metrics/AbcSize

    def self.split_name(name)
      comma_split = name.split(',')
      return [comma_split[1].strip, comma_split[0].strip] if comma_split.length == 2 # gets a reversed name with comma like "Janee, Greg"

      first = (name.split.first || '').strip
      last = ''
      last = name.split.last unless name.split.last == first
      [first, last]
    end

    def tenant
      Tenant.find(tenant_id)
    end

    def self.init_user_from_auth(user, auth)
      user.email = auth.info.email.split(';').first # because ucla has two values separated by ;
      # name is kludgy and many places do not provide them broken out
      user.first_name, user.last_name = split_name(auth.info.name) if auth.info.name
    end
    private_class_method :init_user_from_auth

    # convenience method for updating and returning user
    def update_user_orcid(orcid:, temp_email:)
      raise ArgumentError, 'Cannot update System user ORCID' if id == 0

      update(last_login: Time.new.utc, orcid: orcid)
      update(email: temp_email) if temp_email && email.nil?
      self
    end

    def self.create_user_with_orcid(auth_hash:, temp_email:)
      User.create(first_name: auth_hash[:extra][:raw_info][:first_name], last_name: auth_hash[:extra][:raw_info][:last_name],
                  email: temp_email, tenant_id: nil, last_login: Time.new.utc, orcid: auth_hash[:uid])
    end

    private

    def set_download_block_date
      update(downloads_blocked_changed_at: created_at)
    end

    def sync_download_blocks
      return unless saved_change_to_downloads_blocked?

      redis = Rack::Attack.cache.store
      if downloads_blocked?
        redis.zadd(REDIS_USERS_KEY, 0, id)
      else
        redis.zrem(REDIS_USERS_KEY, id)
      end
      update(downloads_blocked_changed_at: Time.current)
    end
  end
end
