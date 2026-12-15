require 'csv'
module Invoices
  class DpcCalculations
    include ActionView::Helpers::NumberHelper
    include Invoices::CommonMethods

    attr_reader :commitment, :sponsor, :year, :result

    def initialize(sponsor, year)
      @sponsor = sponsor
      @commitment = payment_commitment
      @year = year
      @result = []
    end

    def generate
      raise 'Invalid sponsor' unless sponsor.present?
      raise 'Sponsor contract is not configured' unless commitment.present?

      add_headers
      if sponsor.orgs_included.count > 1
        @journal_prefix = '&nbsp;&nbsp;&nbsp;&nbsp;'
        add_separator
        add_org_totals(sponsor)
      else
        @journal_prefix = ''
        add_journals_total(sponsor)
        add_separator
      end
      result
    end

    def add_org_totals(entity)
      entity.orgs_included.each do |org|
        next if entity.id == org.id

        add_entity_details(org)
        add_journals_total(org)
        add_separator
      end
    end

    def add_journals_total(org)
      org.journals_sponsored.each do |journal|
        add_entity_details(journal, prefix: @journal_prefix)
      end
    end

    def add_headers
      row = ['Entity name', 'DPC consumed']
      row << 'DPC price' if show_dpc_price?
      result << row
    end

    def add_entity_details(entity, prefix: '')
      consumed = consumed_dpc(entity)
      row = ["#{prefix}#{entity.name}", consumed]
      row << formatted_amount(consumed * custom_price_for_year(year)) if show_dpc_price?
      result << row
    end

    private

    def show_dpc_price?
      @show_dpc_price ||= is_custom_tier?(commitment.dpc_tier)
    end

    def consumed_dpc(entity)
      Payments::Sponsor.new(entity, year: year).invoice_identifiers.count
    end

    def payment_commitment
      org = if sponsor.payment_configuration&.covers_dpc?
              sponsor
            else
              sponsor.top_level_org
            end

      org.commitments.where(year: 2026).first
    end
  end
end
