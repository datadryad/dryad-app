class ActionRequiredReportsController < StashEngine::ApplicationController
  before_action :require_user_login
  before_action :set_variables

  def index
    authorize @resource, :make_report?

    @resources = @identifier.resources.joins(:action_reports).distinct
    @resources.select { |r| r.action_reports.last.report.present? }
    respond_to(&:js)
  end

  def new
    authorize @resource, :make_report?

    @partial = 'new'
    @report = @resource.action_reports.last&.report
    if with_salesforce?
      @partial = 'new_with_salesforce'
      unless @report.present?
        text = Stash::Salesforce.case_email_text(case_id: sf_case)
        m = text&.match(/review and address the following:(.*)When you are prepared to resubmit/m)
        @text = m[1].strip if m.present?
        @note = "SF #{Stash::Salesforce.case_num(case_id: sf_case)}" if sf_case.present?
      end
    end
    respond_to(&:js)
  end

  def create
    authorize @resource, :make_report?

    @last_state = @resource.last_curation_activity.status
    return unless StashEngine::CurationActivity.allowed_states(@last_state, @identifier.pub_state).include?('action_required')

    report = ActionRequiredReport.create(resource: @resource, report: params[:report], user: current_user)
    errs = report.errors.full_messages
    if errs.any?
      @error_message = errs[0]
      render 'stash_engine/shared/update_error' and return
    end

    if with_salesforce?
      CurationService.new(resource: @resource, user: current_user, status: 'action_required',
                          note: params[:note] || 'Action required report edited').process
      render :reload and return
    end

    DataReviewLog.create(resource: @resource, journal: @resource.journal, user: current_user,
                         note: 'Author feedback report edited', status: @resource.data_review_logs.last.status)
    render :reload
  end

  private

  def set_variables
    @resource = StashEngine::Resource.find_by(id: params[:resource_id])
    @identifier = @resource.identifier
  end

  def with_salesforce?
    %w[action_required curation].include?(@resource.current_curation_status) && policy(%i[stash_engine admin_datasets]).create_salesforce_case?
  end

  def sf_case
    @sf_case ||= Stash::Salesforce.find_cases_by_doi(@identifier.identifier)&.first&.id
  end
end
