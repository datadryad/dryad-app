class DataReviewLogsController < StashEngine::ApplicationController
  include PublicationMixin

  before_action :require_user_login
  before_action :set_variables

  def index
    authorize @resource, :data_review_log?
    respond_to(&:js)
  end

  def new
    authorize @resource, :data_review?
    respond_to(&:js)
  end

  def create
    authorize @resource, :data_review?

    @log = DataReviewLog.create(resource: @resource, journal: @resource.journal, user: current_user, note: params[:note],
                                status: params[:status])
    errs = @log.errors.full_messages
    if errs.any?
      @error_message = errs[0]
      render 'stash_engine/shared/update_error' and return
    end

    respond_to(&:js)
  end

  def release
    authorize @resource, :data_review?
    release_resource(@resource)
    redirect_to admin_dashboard_path, notice: "Dataset with DOI #{@identifier.identifier} has been released for curation."
  end

  def reject
    authorize @resource, :data_review?
    reject_manuscript(@resource, 'data review process', current_user.id)
    redirect_to admin_dashboard_path, notice: "Dataset with DOI #{@identifier.identifier} has been rejected by your journal."
  end

  private

  def set_variables
    @resource = StashEngine::Resource.find_by(id: params[:resource_id])
    @identifier = @resource.identifier
    @options = @resource.journal&.data_workflow
  end
end
