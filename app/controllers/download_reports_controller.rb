class DownloadReportsController < StashEngine::ApplicationController

  def index
    authorize :index, policy_class: DownloadReportPolicy

    @date = params[:date].to_s.to_date || Date.today
    @downloads = Download.where(created_at: @date.beginning_of_day..@date.end_of_day)
  end
end
