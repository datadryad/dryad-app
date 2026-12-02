module StashEngine
  class TenantsController < ApplicationController
    helper SortableTableHelper
    before_action :require_user_login
    before_action :setup_paging, only: :index

    def index
      authorize %i[stash_engine tenant], :admin?
      setup_consortia

      @tenants = StashEngine::Tenant.with_recursive(
        top_sponsor: [
          StashEngine::Tenant.all.select(:id, { id: :top_sponsor_id }, :sponsor_id),
          StashEngine::Tenant.joins('JOIN top_sponsor ON stash_engine_tenants.id = top_sponsor.sponsor_id')
            .select('top_sponsor.id', { id: :top_sponsor_id }, :sponsor_id)
        ]
      )
        .joins('LEFT OUTER JOIN top_sponsor on stash_engine_tenants.sponsor_id = top_sponsor.top_sponsor_id')
        .joins("LEFT OUTER JOIN payment_configurations pc
          ON pc.partner_type = 'StashEngine::Tenant' AND pc.partner_id = ifnull(top_sponsor.top_sponsor_id, stash_engine_tenants.id)")
        .select({ stash_engine_tenants: ['*'] }, { top_sponsor: [:top_sponsor_id] }, { pc: [:payment_plan] })
        .where('top_sponsor.sponsor_id': nil).distinct

      if params[:id]
        @tenants = @tenants.where(id: params[:id])
      elsif params[:q]
        q = params[:q]
        # search the query in any searchable field
        @tenants = @tenants
          .where('LOWER(short_name) LIKE LOWER(?) OR LOWER(long_name) LIKE LOWER(?) OR LOWER(stash_engine_tenants.id) LIKE LOWER(?)',
                 "%#{q}%", "%#{q}%", "%#{q}%")
      end

      ord = helpers.sortable_table_order(whitelist: %w[id short_name long_name authentication payment_plan partner_display enabled])
      @tenants = @tenants.order(ord)

      if params[:consortium].present?
        rors = StashEngine::Tenant.find(params[:consortium]).ror_ids
        @tenants = @tenants.joins(:tenant_ror_orgs).where(tenant_ror_orgs: { ror_id: rors }).distinct
      end

      # paginate for display
      @tenants = @tenants.includes(%i[logo ror_orgs flag]).page(@page).per(@page_size)
    end

    def show
      @tenant = authorize StashEngine::Tenant.find(params[:id])
      @limits_service = Payments::Sponsor.new(@tenant.limits_sponsor, plan: @payment_plan, year: Date.today.year)
    end

    def edit
      @tenant = authorize StashEngine::Tenant.find(params[:id])
      @payment_configuration = @tenant.payment_configuration || @tenant.build_payment_configuration
      @sponsor_options = StashEngine::Tenant.enabled.where.not(id: @tenant.payers_sponsored.map(&:id))
      respond_to(&:js)
    end

    def update
      @tenant = authorize StashEngine::Tenant.find(params[:id])
      @tenant.update(update_hash)
      errs = @tenant.errors.full_messages
      if errs.any?
        @error_message = errs[0]
        render 'stash_engine/shared/update_error' and return
      end
      update_associations
      respond_to(&:js)
    end

    def new
      @tenant = authorize StashEngine::Tenant.new
      @payment_configuration = @tenant.build_payment_configuration
      @sponsor_options = StashEngine::Tenant.enabled
      respond_to(&:js)
    end

    def create
      h = update_hash
      h[:id] = edit_params[:id]
      @tenant = StashEngine::Tenant.create(h)
      errs = @tenant.errors.full_messages
      if errs.any?
        @error_message = errs[0]
        render 'stash_engine/shared/update_error' and return
      end
      update_associations
      render js: "window.location.search = '?q=#{edit_params[:id]}'"
    end

    private

    def setup_paging
      @page = params[:page] || '1'
      @page_size = if params[:page_size].blank? || params[:page_size].to_i == 0
                     10
                   else
                     params[:page_size].to_i
                   end
    end

    def setup_consortia
      @consortia = [OpenStruct.new(id: '', name: '')]
      rors = StashEngine::TenantRorOrg.select(:ror_id).group(:ror_id).having('count(ror_id) > 1')
      tenants = StashEngine::Tenant.includes([:tenant_ror_orgs]).joins(:tenant_ror_orgs).where(tenant_ror_orgs: { ror_id: rors })
        .distinct.order(:short_name)
      tenants.each do |t|
        if t.tenant_ror_orgs.length > 1 &&
          StashEngine::Tenant.joins(:tenant_ror_orgs).where(tenant_ror_orgs: { ror_id: t.ror_ids }).distinct.length > 2
          @consortia << OpenStruct.new(id: t.id, name: t.short_name)
        end
      end
      @consortia.flatten!
    end

    def update_hash
      valid = %i[partner_display enabled short_name long_name flag_attributes payment_configuration_attributes]
      update = edit_params.slice(*valid)
      update[:sponsor_id] = edit_params[:sponsor_id].presence
      update[:campus_contacts] = edit_params[:campus_contacts].split("\n").map(&:strip).to_json
      auth = {
        strategy: edit_params[:authentication][:strategy],
        ranges: edit_params[:authentication][:ranges].present? ? edit_params[:authentication][:ranges].split("\n").map(&:strip) : nil,
        entity_id: edit_params[:authentication][:entity_id].presence,
        entity_domain: edit_params[:authentication][:entity_domain].presence,
        email_domain: edit_params[:authentication][:email_domain].presence
      }
      update[:authentication] = auth.compact.to_json
      update
    end

    def update_associations
      if edit_params.key?(:logo) && edit_params[:logo] != @tenant.logo&.data
        @tenant.logo = StashEngine::Logo.new unless @tenant.logo.present?
        @tenant.logo.data = edit_params[:logo]
        @tenant.logo.save
      end

      if edit_params.key?(:ror_orgs)
        orgs = edit_params[:ror_orgs].split("\n")
        if @tenant.ror_ids.difference(orgs).any? || orgs.difference(@tenant.ror_ids).any?
          @tenant.tenant_ror_orgs.destroy_all
          orgs.each { |o| StashEngine::TenantRorOrg.create(ror_id: o.strip, tenant_id: @tenant.id) }
        end
      end

      @tenant.reload
    end

    def edit_params
      params.permit(:id, :short_name, :long_name, :logo, :campus_contacts, :enabled, :partner_display, :ror_orgs, :sponsor_id,
                    flag_attributes: %i[id note _destroy],
                    payment_configuration_attributes:
                    %i[id payment_plan covers_dpc covers_ldf ldf_limit yearly_ldf_limit ldf_limit_notification submitter_contact _destroy],
                    authentication: %i[strategy ranges entity_id entity_domain email_domain])
    end

  end
end
