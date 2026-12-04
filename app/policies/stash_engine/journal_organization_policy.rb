module StashEngine
  class JournalOrganizationPolicy < ApplicationPolicy

    def index?
      @user.system_user?
    end

    def show?
      index?
    end

    def edit?
      @user.min_manager?
    end

    def update?
      edit?
    end

    def create?
      @user.min_manager?
    end

    def new?
      create?
    end

  end
end
