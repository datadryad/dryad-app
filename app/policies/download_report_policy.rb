class DownloadReportPolicy < ApplicationPolicy
  def index?
    @user.superuser?
  end
end
