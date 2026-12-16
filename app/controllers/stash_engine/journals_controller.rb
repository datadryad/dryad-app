module StashEngine
  class JournalsController < ApplicationController
    helper SortableTableHelper
    before_action :require_user_login, except: :public
    before_action :setup_paging, only: :index

    def public
      params.permit(:q)
      params[:sort] = 'title' if params[:sort].blank?

      ord = helpers.sortable_table_order(whitelist: %w[title payment_plan sponsor_id root_org_id default_to_ppr integrated_at])

      @journals = Journal.with_sponsorship.where("payment_plan is not null or integrated_at >= '#{2.years.ago}'").order(ord, title: :asc)
        .preload(:sponsor).preload(:issns)

      respond_to(&:html)
    end

    def index
      setup_sponsors

      @journals = authorize StashEngine::Journal.with_sponsorship

      if params[:id]
        @journals = @journals.where(id: params[:id])
      elsif params[:q]
        q = params[:q]
        # search the query in any searchable field
        @journals = @journals.left_outer_joins(%i[alternate_titles issns])
          .where(
            'LOWER(stash_engine_journals.title) LIKE LOWER(?)
            OR LOWER(stash_engine_journal_titles.title) LIKE LOWER(?)
            OR stash_engine_journal_issns.id LIKE ?',
            "%#{q.strip}%", "%#{q.strip}%", "%#{q.strip}%"
          ).distinct
      end

      @journals = @journals.where('sponsor_id= ?', params[:sponsor]) if params[:sponsor].present?

      ord = helpers.sortable_table_order(whitelist: %w[title default_to_ppr payment_plan sponsor_id root_org_id])
      @journals = @journals.order(ord)

      # paginate for display
      @journals = @journals.page(@page).per(@page_size).includes(%i[flag issns sponsor])
    end

    def show
      @journal = authorize StashEngine::Journal.find(params[:id])
    end

    def edit
      @journal = authorize StashEngine::Journal.find(params[:id])
      respond_to(&:js)
    end

    def update
      @journal = authorize StashEngine::Journal.find(params[:id])
      @journal.update(update_hash)
      errs = @journal.errors.full_messages
      @journal.issns.each { |is| errs.concat(is.errors.full_messages) }
      if errs.any?
        @error_message = errs[0]
        render 'stash_engine/shared/update_error' and return
      end
      @journal.reload
      respond_to(&:js)
    end

    def new
      @journal = authorize StashEngine::Journal.new
      @payment_configuration = @journal.build_payment_configuration
      respond_to(&:js)
    end

    def create
      @journal = StashEngine::Journal.create(update_hash)
      errs = @journal.errors.full_messages
      @journal.issns.each { |is| errs.concat(is.errors.full_messages) }
      if errs.any?
        @error_message = errs[0]
        render 'stash_engine/shared/update_error' and return
      end
      render js: "window.location = '#{journal_path(@journal)}'"
    end

    private

    def setup_paging
      @page = params[:page] || '1'
      @page_size = if params[:page_size].blank? || params[:page_size].to_i == 0
                     10
                   else
                     params[:page_size].to_i
                   end
    end

    def setup_sponsors
      @sponsors = [OpenStruct.new(id: '', name: '')]
      @sponsors << StashEngine::JournalOrganization.all.order(:name).map { |o| OpenStruct.new(id: o.id, name: o.name) }
      @sponsors.flatten!
    end

    def update_hash
      valid = %i[title preprint_server default_to_ppr allow_review_workflow manuscript_number_regex peer_review_custom_text journal_code
                 flag_attributes payment_configuration_attributes]
      update = edit_params.slice(*valid).to_h
      update[:sponsor_id] = edit_params[:sponsor_id].presence if edit_params.key?(:sponsor_id)
      %i[api_contacts notify_contacts review_contacts].each do |contacts|
        update[contacts] = edit_params[contacts].to_s.split("\n").map(&:strip).to_json if edit_params.key?(contacts)
      end
      update[:data_workflow] = edit_params[:data_workflow].to_s.split("\n").map(&:strip) if edit_params.key?(:data_workflow)
      update[:issns_attributes] = update_issns if edit_params.key?(:issn)
      update[:alternate_titles_attributes] = update_alts if edit_params.key?(:alt_title)
      update
    end

    def update_issns
      issns = edit_params[:issn].split("\n").map(&:strip).uniq
      return issns.map { |id| { issn: id } } unless @journal&.issns&.any?

      @journal.issns.where.not(id: issns).destroy_all
      issns.reject { |id| @journal.issns.map(&:id).include?(id) }.map { |id| { issn: id } }
    end

    def update_alts
      alts = edit_params[:alt_title].split("\n").map(&:strip)
      return alts.map { |str| { title: str } } unless @journal&.alternate_titles&.any?

      @journal.alternate_titles.where.not(title: alts).destroy_all
      alts.reject { |str| @journal.alternate_titles.map(&:title).include?(str) }.map { |str| { title: str } }
    end

    def edit_params
      params.permit(:id, :title, :issn, :alt_title, :notify_contacts, :review_contacts, :api_contacts,
                    :preprint_server, :journal_code, :manuscript_number_regex, :peer_review_custom_text, :sponsor_id,
                    :default_to_ppr, :allow_review_workflow, :flag, :note, :data_workflow,
                    flag_attributes: %i[id note _destroy],
                    payment_configuration_attributes: %i[id payment_plan covers_ldf ldf_limit yearly_ldf_limit ldf_limit_notification _destroy])
    end
  end
end
