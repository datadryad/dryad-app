module StashEngine
  class UserPolicy < ApplicationPolicy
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

    def merge?
      edit?
    end

    def merge_popup?
      merge?
    end

    def api_application?
      edit?
    end

    def internal_profile?
      @user.min_manager?
    end

    def block_downloads?
      @user.min_manager?
    end

    def unblock_downloads?
      @user.min_manager?
    end
  end
end
