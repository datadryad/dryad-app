module StashEngine
  class ResourcePolicy < ApplicationPolicy

    def index?
      @user.min_admin?
    end

    def create?
      @user.present?
    end

    def new?
      create?
    end

    def revise?
      return false if @record.last_curation_activity&.status == 'awaiting_payment' && @record.payment&.pay_with_invoice?

      @record.users.include?(@user)
    end

    def withdraw?
      @record.creator == @user || @record.submitter == @user || (@user.min_app_admin? && @record.editor == @user) || @user.min_manager?
    end

    def destroy?
      withdraw? && @record.current_resource_state&.resource_state == 'in_progress'
    end

    def curate?
      return @record.tenant_id == @user.tenant_id if @user.roles.tenant_roles.curator.present?

      @user.min_curator?
    end

    def data_review_log?
      (@record.journal&.data_workflow.present? || @record.identifier.data_review_logs.present?) &&
      (@user.min_curator? || @record.journal&.users&.include?(@user))
    end

    def data_review?
      data_review_log? && @record.last_curation_activity&.status == 'data_review'
    end

    def make_report?
      data_review? || @user.min_app_admin?
    end

    def curator_edit?
      (curate? &&
      (@record.current_resource_state&.resource_state == 'submitted')) ||
      (@record.current_resource_state&.resource_state == 'in_progress' && @record&.user_id == @user.id)
    end

    def flag?
      @user.system_user?
    end

    def change_status?
      @record.curatable? || @user.min_manager?
    end

    class VersionScope
      def initialize(user, scope)
        @user = user
        @scope = scope
      end

      def resolve
        if @user.nil?
          @scope.with_visibility(states: %w[published embargoed])
        elsif @user.min_app_admin?
          @scope.all
        else
          tenant_admin = (@user.tenant_id if @user.roles.tenant_roles.admin.present?)
          @scope.with_visibility(states: %w[published embargoed],
                                 tenant_id: tenant_admin,
                                 funder_ids: @user.funders.map(&:funder_id),
                                 journal_issns: @user.journals_as_admin.map(&:single_issn),
                                 user_id: @user.id)
        end
      end

      private

      attr_reader :user, :scope
    end
  end
end
