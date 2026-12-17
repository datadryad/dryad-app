class DownloadReportsController < StashEngine::ApplicationController

  def index
    authorize :index, policy_class: DownloadReportPolicy

    @user_id = params[:user_id].to_i
    @date = params[:date].to_s.to_date || Date.today
    @downloads = Download.where(created_at: @date.beginning_of_day..@date.end_of_day)
    @downloads = @downloads.where(user_id: @user_id) unless @user_id.zero?
  end
end
