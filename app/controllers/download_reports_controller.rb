class DownloadReportsController < StashEngine::ApplicationController

  def index
    authorize :index, policy_class: DownloadReportPolicy

    @user_id = params[:user_id].to_i
    @date = params[:date].to_s.to_date || Date.today
    @downloads = Download.where(created_at: @date.beginning_of_day..@date.end_of_day)
    @downloads = @downloads.where(user_id: @user_id) unless @user_id.zero?
  end

  def by_ip
    authorize :index, policy_class: DownloadReportPolicy

    @ip = params[:ip]
    @date = params[:date].to_s.to_date if params[:date].present?
    @downloads = Download.where("ip like '#{@ip}%'")
    @downloads = @downloads.where(created_at: @date.beginning_of_day..@date.end_of_day) if @date
  end

  def by_file
    authorize :index, policy_class: DownloadReportPolicy

    @file_id = params[:file_id].to_i
    @file = StashEngine::DataFile.find(@file_id)
    @date = params[:date].to_s.to_date if params[:date].present?
    @downloads = Download
    @downloads = @downloads.where(created_at: @date.beginning_of_day..@date.end_of_day) if @date
    @downloads = @downloads.where(file_id: @file_id) unless @file_id.zero?
  end

  def by_resource
    authorize :index, policy_class: DownloadReportPolicy

    @resource_id = params[:resource_id].to_i
    @date = params[:date].to_s.to_date if params[:date].present?
    @resource = StashEngine::Resource.find(@resource_id)
    @downloads = Download
    @downloads = @downloads.where(created_at: @date.beginning_of_day..@date.end_of_day) if @date
    @downloads = @downloads.where(resource_id: @resource_id) unless @resource_id.zero?
  end
end
