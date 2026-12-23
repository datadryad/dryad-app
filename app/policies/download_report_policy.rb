class DownloadReportPolicy < ApplicationPolicy
  def index?
    @user.superuser?
  end

  def by_ip?
    @user.superuser?
  end

  def by_file?
    @user.superuser?
  end

  def by_resource?
    @user.superuser?
  end
end
