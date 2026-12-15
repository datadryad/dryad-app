# frozen_string_literal: true

require 'csv'

module Invoices
  class Generate
    include ActionView::Helpers::NumberHelper
    include Reports::BaseS3Report

    attr_reader :commitment, :sponsor, :year, :csv

    def initialize(sponsor, year, update_carryovers: false)
      @sponsor = sponsor
      @year = year
      @commitment = year_commitment
      @csv = []
      filename = "#{StashEngine::GenericFile.sanitize_file_name(PayerDetailsService.new(sponsor).name)}_#{year}_invoice.pdf"
      @file_path = "#{Rails.env}/#{year}/#{filename}"
      @update_carryovers = update_carryovers
    end

    def as_pdf
      raise 'Invalid sponsor' unless sponsor.present?

      pdf, invoice_total = invoice_pdf
      if upload_to_s3(pdf, @file_path, s3_bucket_name: APP_CONFIG.s3.invoices_bucket)
        inv = SponsorInvoice.find_or_initialize_by(sponsor: sponsor, year: year)
        return inv.update(s3_key: @file_path, amount: invoice_total)
      end
      false
    end

    def invoice_pdf(draft: false)
      invoice_data, invoice_total = Invoices::Calculations.new(commitment, sponsor, year, update_carryovers: @update_carryovers).generate
      summary = Invoices::Summary.new(invoice_data).generate_pdf

      # DPC subtotals
      dpc_subtotal = nil
      if sponsor.is_a?(StashEngine::JournalOrganization)
        dpc_data = Invoices::DpcCalculations.new(sponsor, year).generate
        dpc_subtotal = Invoices::Summary.new(dpc_data).generate_pdf
      end

      pdf = generate_identifiers_list(summary, dpc_subtotal, draft: draft)
      [pdf, invoice_total]
    end

    private

    def year_commitment
      sponsor.commitments.find_by(year: year)
    end

    def generate_identifiers_list(summary, dpc_subtotal, draft: false)
      return if sponsor.blank?

      template_path = Rails.root.join('app', 'views', 'payment_details', 'pdf_identifiers.html.erb')
      html_template = File.read(template_path)

      # Create an ERB template with the HTML
      erb_template = ERB.new(html_template)
      context = PdfTemplateContext.new
      context.instance_variable_set(:@draft, draft)
      context.instance_variable_set(:@calculations, summary)
      context.instance_variable_set(:@dpc_subtotal, dpc_subtotal)
      assign_variables(context)
      rendered_html = erb_template.result(context.instance_eval { binding })

      Grover.new(rendered_html).to_pdf
    end

    def assign_variables(context)
      if sponsor.payment_configuration && !sponsor.payment_configuration.covers_dpc? && sponsor.payment_configuration.covers_ldf?
        sponsor.payment_sponsor != sponsor && sponsor.payment_sponsor.payment_configuration&.covers_dpc?
        context.instance_variable_set(:@dpc_sponsor_name, sponsor.payment_sponsor.name)
      end
      context.instance_variable_set(:@sponsor, sponsor)
      context.instance_variable_set(:@identifiers, Payments::Sponsor.new(sponsor, year: year).invoice_identifiers)
      context.instance_variable_set(:@current_year, year)
      context.instance_variable_set(:@year, year + 1)
      context.instance_variable_set(:@sponsor_type, sponsor_type)
    end

    def sponsor_type
      case sponsor.class.name
      when 'StashEngine::Tenant'
        'Institutional Partner'
      when 'StashEngine::JournalOrganization'
        'Publishing partner'
      else
        ''
      end
    end
  end
end
