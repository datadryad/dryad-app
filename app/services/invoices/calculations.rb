require 'csv'
# rubocop:disable Metrics/ClassLength
module Invoices
  class Calculations
    include ActionView::Helpers::NumberHelper
    include Invoices::CommonMethods

    attr_reader :commitment, :sponsor, :year, :result, :update_carryovers

    def initialize(payment_commitment, sponsor, year, update_carryovers: false)
      @commitment = payment_commitment
      @sponsor = sponsor
      @year = year
      @result = []
      @dpc_overage_charges = 0
      @covers_dpc = sponsor&.payment_configuration&.covers_dpc?
      @covers_ldf = sponsor&.payment_configuration&.covers_ldf?
      @update_carryovers = update_carryovers
    end

    def generate
      raise 'Invalid sponsor' unless sponsor.present?
      raise 'Sponsor contract is not configured' unless commitment.present?

      @current_invoice_total = current_commitment.asf_due + current_commitment.dpc_commitment_price + current_commitment.ldf_commitment.to_f
      @asf_prepaid_for_next_year = current_commitment.asf_prepaid - @current_invoice_total
      @current_invoice_payment = @asf_prepaid_for_next_year > 0 ? 0 : @current_invoice_total - current_commitment.asf_prepaid
      @prepay_carryover_used = [@current_invoice_total, current_commitment.asf_prepaid].min
      @total_next_invoice = @current_invoice_total
      @asf_prepaid_for_next_year = 0 if @asf_prepaid_for_next_year < 0

      # contract details
      add_contract_details
      add_prepayment_summary

      # current year invoice summary
      current_year_invoice_summary

      # next year invoice summary
      next_year_invoice_summary

      # remaining prepayment
      following_year_summary
      set_next_year_carryovers

      [result, @current_invoice_total]
    end

    private

    def current_year_invoice_summary
      @future_year = year + 1
      add_invoice_summary
      add_dpc_year_usage if @covers_dpc
      return unless @covers_ldf

      add_ldf_year_usage
    end

    def next_year_invoice_summary
      return unless next_commitment

      @future_year = next_commitment.year + 1
      prepayment_balance
      next_year_summary
      invoice_totals
    end

    # rubocop:disable Metrics/AbcSize
    def add_contract_details
      result << ([''] + commitment_records.map { |item| "Year #{item.year_index}" })
      result << (['Year'] + commitment_records.map(&:year))
      result << (['Annual Service Fee'] + commitment_records.map(&:asf).map { |a| formatted_amount(a) })
      if show_discount?(commitment)
        result << (["Discount - #{commitment.commitment_years} year"] + commitment_records.map(&:period_discount).map { |a| percent(a) })
      end
      if show_consortium_discount?(commitment)
        result << (['Discount - Consortium'] + commitment_records.map(&:consortium_discount).map do |a|
          percent(a)
        end)
      end
      result << (['Annual Service Fee Due'] + commitment_records.map(&:asf_due).map { |a| formatted_amount(a) })
      result << (['Prepaid (Flexible)'] + commitment_records.map(&:asf_prepaid).map { |a| formatted_amount(a) })
      add_separator
    end

    def add_prepayment_summary
      return unless show_prepayment?

      result << ['Beginning of Year Prepaid Balance', formatted_amount(current_commitment.asf_prepaid)]
      result << ['Prepay Consumed at Invoiced', formatted_amount([@current_invoice_total, current_commitment.asf_prepaid].min)]
      result << ['Prepaid Balance After Invoice', formatted_amount(@asf_prepaid_for_next_year)]
      add_separator
    end

    def add_invoice_summary
      asf_subtotal = current_commitment.asf * (100 - current_commitment.period_discount) / 100
      asf_paid = current_commitment.asf_due
      raise('Annual service fee Paid do not match') if asf_paid != asf_subtotal * (100 - current_commitment.consortium_discount) / 100

      result << ["#{year} Invoice Summary:", '']
      result << ['Annual Service Fee', formatted_amount(current_commitment.asf)]
      if show_discount?(current_commitment)
        result << ["Discount (Year #{current_commitment.year_index})",
                   formatted_amount(-1 * current_commitment.asf * current_commitment.period_discount / 100)]
      end
      result << ['Annual Service Fee Subtotal', formatted_amount(asf_subtotal)]
      if show_consortium_discount?(current_commitment)
        result << ['Discount (Consortium)',
                   formatted_amount(-1 * asf_subtotal * current_commitment.consortium_discount / 100)]
      end
      result << ['Annual Service Fee Paid', formatted_amount(asf_paid)]
      result << ['Data Publishing Charge Paid', formatted_amount(current_commitment.dpc_commitment_price)] if @covers_dpc
      result << ['Large Data Paid', formatted_amount(current_commitment.ldf_commitment)] if @covers_ldf
      result << ['Additional Prepayment', formatted_amount(current_commitment.asf_prepaid)] if show_prepayment?
      result << ['Total Due for CY26', formatted_amount(@current_invoice_total)]
      result << ['Prepay Carryover Used', formatted_amount([@current_invoice_total, current_commitment.asf_prepaid].min)] if show_prepayment?
      result << ['Total Paid', formatted_amount(@current_invoice_payment)]
      result << ['Prepay Balance Remaining for Future Use', formatted_amount(@asf_prepaid_for_next_year)] if show_prepayment?
      add_separator
    end

    def add_dpc_year_usage
      total = current_commitment.dpc_commitment + current_commitment.dpc_carryover
      @dpc_for_next_year = total - consumed_dpc
      @dpc_overage_charges = 0
      dpc_overage_charges_label = "Total DPC Remaining for Carryover to #{year + 1}"

      if @dpc_for_next_year < 0
        dpc_overage_charges_label = "Total DPC Additional amount due for #{year + 1}"
        @dpc_overage_charges = if is_custom_tier?(current_commitment.dpc_tier)
                                 # user custom tier price for the year per dataset for overage
                                 @dpc_for_next_year * custom_price_for_year(year)
                               else
                                 # user rule of $125 per dataset for overage
                                 @dpc_for_next_year * 125
                               end
        @dpc_overage_charges = @dpc_overage_charges.abs
        @dpc_for_next_year = 0
      end

      @total_next_invoice += @dpc_overage_charges
      result << ["#{year} Usage Summary:", '']
      result << ["Total DPC Available to use in #{year}", total]
      result << ["DPC Commitment Paid in #{year}", current_commitment.dpc_commitment]
      result << ['DPC Carryover from Previous Year', current_commitment.dpc_carryover]
      result << ["Total DPC Consumed in #{year}", consumed_dpc]
      result << [dpc_overage_charges_label, total - consumed_dpc]
      add_separator

      result << ["#{year} Overage", '']
      result << ['DPC Charge (only applies for overage)', formatted_amount(-@dpc_overage_charges)]
      add_separator
    end

    def add_ldf_year_usage
      if @covers_ldf && @commitment.ldf_commitment.to_i.zero?
        @ldf_for_next_year = 0
        result << ["Large Data Available to use in #{year}", 'Unlimited']
        result << ["Large Data Commitment in #{year}", 'Unlimited']
      else
        total = @commitment.ldf_commitment.to_f + @commitment.ldf_carryover.to_f
        @ldf_for_next_year = total - consumed_ldf

        result << ["Large Data Available to use in #{year}", formatted_amount(total)]
        result << ["Large Data Commitment in #{year}", formatted_amount(@commitment.ldf_commitment)]
      end
      result << ['Large Data Carryover from Previous Year', formatted_amount(@commitment.ldf_carryover.to_f)]
      result << ['Total Large Data Consumed', formatted_amount(consumed_ldf)]
      result << ["Total Large Data Remaining for Carryover to #{year + 1}", formatted_amount(@ldf_for_next_year)]

      add_separator
    end

    def prepayment_balance
      @prepayment_used = 0
      return unless show_prepayment?

      @prepayment_used = @dpc_overage_charges
      remaining_prepayment = @asf_prepaid_for_next_year - @prepayment_used

      result << ['2027 Starting Prepayment Balance', formatted_amount(@asf_prepaid_for_next_year)]
      result << ["#{year} Additional Charges for Usage above Commitment", formatted_amount(@dpc_overage_charges)]
      result << ['Prepayment Used to Cover Additional Charges', formatted_amount(@prepayment_used)]
      result << ['Prepayment Balance Available for Future Use', formatted_amount(remaining_prepayment)]
      add_separator
    end

    def next_year_summary
      return unless next_commitment

      asf_subtotal = next_commitment.asf * (100 - next_commitment.period_discount) / 100
      asf_paid = next_commitment.asf_due
      raise('Annual service fee Paid do not match') if asf_paid != asf_subtotal * (100 - next_commitment.consortium_discount) / 100

      result << ["#{next_commitment.year} Invoice Summary:", '']
      result << ['Annual Service Fee', formatted_amount(next_commitment.asf)]
      if show_discount?(next_commitment)
        result << ["Discount (Year #{next_commitment.year_index})",
                   formatted_amount(-1 * next_commitment.asf * next_commitment.period_discount / 100)]
      end
      result << ['Annual Service Fee Subtotal', formatted_amount(asf_subtotal)]
      if show_consortium_discount?(next_commitment)
        result << ['Discount (Consortium)',
                   formatted_amount(-1 * asf_subtotal * next_commitment.consortium_discount / 100)]
      end
      result << ['Annual Service Fee Due', formatted_amount(next_commitment.asf_due)]
      add_separator
      @total_next_invoice = next_commitment.asf_due + next_commitment.dpc_commitment_price + next_commitment.ldf_commitment.to_f

      if @covers_dpc
        result << ["#{next_commitment.year} Data Publishing Charge (# of datasets)", next_commitment.dpc_commitment]
        result << ["#{year} Data Publishing Charge Carryover Credit", [0, @dpc_for_next_year].max]
        result << ["Total Data Publishing Charge Available in #{next_commitment.year}", next_commitment.dpc_commitment + @dpc_for_next_year]
        result << ['Data Publishing Charge - Amount due', formatted_amount(next_commitment.dpc_commitment_price)]
        add_separator
      end
      next_year_ldf
    end

    def next_year_ldf
      return unless @covers_ldf

      if next_commitment.covers_ldf? && next_commitment.ldf_commitment.to_i.zero?
        result << ["#{next_commitment.year} Large Data Fee - Invoice Amount", 'Unlimited']
        result << ["#{year} Large Data Fee - Carryover Credit (Due)", formatted_amount(@ldf_for_next_year)]
        result << ["Large Data Fee Available in #{next_commitment.year}", 'Unlimited']
        add_separator
        return
      end

      result << ["#{next_commitment.year} Large Data Fee - Invoice Amount", formatted_amount(next_commitment.ldf_commitment)]
      result << ["#{year} Large Data Fee - Carryover Credit (Due)", formatted_amount(@ldf_for_next_year)]
      result << ["Large Data Fee Available in #{next_commitment.year}", formatted_amount(next_commitment.ldf_commitment + @ldf_for_next_year)]
      add_separator
    end

    def invoice_totals
      invoice_with_charges = @total_next_invoice + @prepayment_used
      if invoice_with_charges <= @asf_prepaid_for_next_year
        @prepayment_used = invoice_with_charges
        total_invoiced = 0
      else
        @prepayment_used = @asf_prepaid_for_next_year
        total_invoiced = @asf_prepaid_for_next_year - invoice_with_charges
      end

      result << ["#{next_commitment.year} Amount Due", formatted_amount(@total_next_invoice)]
      result << ['Additional Charges Applied', formatted_amount(@dpc_overage_charges)]
      result << ['Prepayment Credit Applied', formatted_amount(@prepayment_used)] if show_prepayment?
      result << ["#{next_commitment.year} Amount Invoiced", formatted_amount(total_invoiced.abs)]
      add_separator
    end

    def following_year_summary
      return unless show_prepayment?

      result << ["Prepayment Remaining for #{@future_year}",
                 formatted_amount([@asf_prepaid_for_next_year - @prepayment_used.to_f, 0].max)]
      add_separator
    end

    # rubocop:enable Metrics/AbcSize
    def add_separator
      result << ['']
    end

    def set_next_year_carryovers
      return unless update_carryovers

      next_commitment&.update(
        dpc_carryover: @dpc_for_next_year,
        ldf_carryover: @ldf_for_next_year,
        asf_prepaid: [@asf_prepaid_for_next_year - @prepayment_used.to_f, 0].max,
        note: "Set carryover values for #{next_commitment.year}"
      )
    end

    def consumed_dpc
      @consumed_dpc ||= Payments::Sponsor.new(sponsor, year: year).invoice_identifiers.count
    end

    def consumed_ldf
      @consumed_ldf ||= Payments::Sponsor.new(sponsor, year: year).spent_ldf
    end

    def commitment_records
      @commitment_records ||= PaymentCommitment.where(batch: commitment.batch).order(year_index: :asc)
    end

    def current_commitment
      @current_commitment ||= commitment_records.find { |item| item.year.to_i == year.to_i }
    end

    def next_commitment
      @next_commitment ||= PaymentCommitment.where(year: year + 1, sponsor: sponsor).first
    end

    def show_prepayment?
      current_commitment.asf_prepaid.to_f > 0
    end

    def show_discount?(commitment_record)
      commitment_record.period_discount.to_f > 0
    end

    def show_consortium_discount?(commitment_record)
      commitment_record.consortium_discount.to_f > 0
    end
  end
end
# rubocop:enable Metrics/ClassLength
