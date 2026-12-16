class BlockedIpPolicy < ApplicationPolicy
  def index?
    @user.superuser?
  end

  def new?
    index?
  end

  def create?
    index?
  end

  def edit?
    index?
  end

  def block?
    index?
  end

  def unblock?
    index?
  end

  def update?
    index?
  end

  def destroy?
    index?
  end

  def redis_keys?
    index?
  end
end
