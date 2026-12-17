class PaymentDetailsController < StashEngine::ApplicationController
  before_action :require_user_login
  before_action :set_sponsor, except: :identifier
  before_action :setup_paging, only: %i[sponsor dashboard show]

  helper StashEngine::SortableTableHelper
  helper StashEngine::AdminHelper

  def sponsor
    authorize current_user, policy_class: PaymentDetailsPolicy
    @identifiers = @service.identifiers.page(@page).per(@page_size)
  end

  def edit
    respond_to(&:js)
  end

  def update
    if @sponsor.update(edit_params)
      respond_to(&:js)
    else
      flash.now[:alert] = @sponsor.errors.full_messages.join(', ')
      respond_to do |format|
        format.js { render 'edit' }
      end
    end
  end

  def identifier
    authorize current_user, policy_class: PaymentDetailsPolicy

    @service = Payments::Identifier.new(params[:id])
    @identifier = @service.identifier
    @payment_sponsor = @service.payment_sponsor
    @limits_sponsor = @service.limits_sponsor
    @payment_sponsor_details = PayerDetailsService.new(@payment_sponsor).details
    @limits_sponsor_details = PayerDetailsService.new(@limits_sponsor).details

    @total_ldf = @service.total_ldf

    @price_calculation = ResourceFeeCalculatorService.new(@identifier.latest_resource).calculate({})
  end

  def dashboard
    authorize @sponsor, policy_class: PaymentDetailsPolicy
    start = Payments::Sponsor.new(@sponsor, plan: @payment_plan).identifiers.publicly_viewable.pluck(:publication_date).min&.year || Date.today.year
    @years = (start..Date.today.year).to_a
    identifiers = @service.identifiers
    identifiers = identifiers.send(params[:status]) if params[:status].present?
    @identifiers = identifiers.order(setup_order).page(@page).per(@page_size)
    @limits_details = PayerDetailsService.new(@sponsor.limits_sponsor).details
    @higher_level = @sponsor.class.method_defined?(:payers_sponsored) && @sponsor.payers_sponsored.reject { |y| y == @sponsor }.present?
    respond_to do |format|
      format.html { respond_to(&:html) }
      format.csv do
        helpers.csv_headers('DryadPartnerReport')
        self.response_body = identifier_enumerator
      end
    end
  end

  private

  def set_sponsor
    @sponsor = case params[:type]
               when 'institution'
                 StashEngine::Tenant.find(params[:id])
               when 'journal'
                 StashEngine::Journal.find(params[:id])
               when 'publisher'
                 StashEngine::JournalOrganization.find(params[:id])
               when 'funder'
                 StashEngine::Funder.find(params[:id])
               else
                 raise "Unknown sponsor type: #{params[:type]}"
               end
    @calculation_year = params[:year] || Date.today.year
    @payment_plan = params[:plan] || '2025'
    @sponsor_details = PayerDetailsService.new(@sponsor).details
    @service = Payments::Sponsor.new(@sponsor, plan: @payment_plan, year: @calculation_year)
    @limits_service = Payments::Sponsor.new(@sponsor.limits_sponsor, plan: @payment_plan, year: @calculation_year)
  end

  def setup_paging
    @page = params[:page] || 1
    @page_size = 25 if params[:page_size].blank? || params[:page_size].to_i == 0
    @page_size ||= params[:page_size].to_i
  end

  def setup_order
    if params[:sort].blank?
      params[:sort] = 'created_at'
      params[:direction] = 'desc'
    end
    helpers.sortable_table_order(whitelist: %w[created_at publication_date last_invoiced_file_size])
  end

  def edit_params
    params.permit(payment_configuration_attributes: %i[id payment_plan covers_ldf ldf_limit yearly_ldf_limit ldf_limit_notification submitter_contact
                                                       _destroy])
  end

  def identifier_enumerator
    Enumerator.new do |rows|
      head = ['DOI', 'Title', 'Publication status', 'Publication date', 'Current size', 'Last invoiced size']
      head << 'DPC paid by' if @higher_level
      head << 'Sponsored LDF' << 'User paid LDF'
      rows << head.to_csv(row_sep: "\r\n")
      @identifiers.find_each do |ident|
        res = ident.latest_resource
        ds = [ident.identifier, res.title&.strip_tags, ident.pub_state.upcase_first, ident.publication_date, res.total_file_size,
              ident.last_invoiced_file_size]
        ds << ident.payer_name if @higher_level
        ldf = ident.sponsored_payment_logs.sum(:ldf)
        sum = ident.payments.paid.sum(:amount)
        ds << (ldf > 0 ? ActionController::Base.helpers.number_to_currency(ldf) : '')
        ds << (sum > 0 ? ActionController::Base.helpers.number_to_currency(sum) : '')
        rows << ds.to_csv(row_sep: "\r\n")
      end
    end
  end

end
