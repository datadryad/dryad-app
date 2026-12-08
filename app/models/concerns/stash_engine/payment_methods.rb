require 'active_support/concern'
# rubocop:disable Metrics/ModuleLength
module StashEngine
  module PaymentMethods
    extend ActiveSupport::Concern

    # Check if the user must pay for this identifier, or if payment is
    # otherwise covered - but send waivers to stripe
    # if payer has a LDF limit set and it is reached:
    #  - institution should pay DPC
    #  - user pays LDF calculated as per institution
    # returns false if the user chooses to pay via invoice
    def user_must_pay?
      return false if old_system_valid_payer?
      return false if collection?
      return false if waiver? && old_payment_system
      if sponsored?
        return PaymentLimitsService.new(latest_resource, payer).limits_exceeded?
      elsif waiver? && payer_2025?
        return false if ResourceFeeCalculatorService.new(latest_resource).calculate({})[:total].zero?
      end

      true
    end

    def user_paid_dpc?
      dpc_payment&.payment_type == 'ResourcePayment'
    end

    def payer
      return @payer if defined?(@payer)

      @payer = sponsor
      @payer
    end

    def payer_2025?(current_payer = nil)
      return false if old_payment_system

      current_payer ||= payer
      return true if current_payer.nil?

      PayersService.new(current_payer).is_2025_payer?
    end

    def payer_name
      return 'Submitter' if payer.nil?

      payer_record = payer
      case payer_record.class.to_s
      when 'StashEngine::Journal'
        payer_record.title
      when 'StashEngine::Tenant'
        payer_record.long_name || payer_record.short_name
      when 'StashEngine::Funder'
        payer_record.name
      end
    end

    def payment_needed?
      # if payment is via invoice, then user_must_pay returns false
      # since the user does not have to pay anything right now

      # should continue if we have an invoice OR user_must_pay
      should_continue = payments.last&.pay_with_invoice? || user_must_pay?
      return false unless should_continue
      return false if old_payment_system

      if payments.any?
        invoicer = Stash::Payments::StripeInvoicer.new(payments.last.resource)
        # invoice exists and is paid, payment is not needed
        return false if invoicer.invoice_created? && invoicer.invoice_paid?
        # invoice exists and is not paid, payment is needed
        return true if invoicer.invoice_created? && payments.last.created?
        # invoice was voided, continue if user_must_pay?
        return false if invoicer.invoice_created? && payments.last.void? && !user_must_pay?
      end

      if sponsor.nil?
        return false if ResourceFeeCalculatorService.new(latest_resource).fully_paid?
      else
        return false unless last_invoiced_file_size.to_i.zero?
      end

      true
    end

    def sponsor
      if funder_will_pay?
        funder_payment_info&.payer_funder
      elsif institution_will_pay?
        latest_resource&.tenant
      elsif journal_will_pay?
        journal
      end
    end

    def sponsored?
      payer.present?
    end

    # Payers that are:
    #  - not on 2025 plan
    def old_system_valid_payer?(current_payer: payer)
      current_payer = PayersService.new(current_payer).payment_sponsor
      return false if current_payer.blank?
      return false if payer_2025?(current_payer) || old_payment_system

      current_payer.payment_configuration&.valid_payer?
    end

    def record_payment
      # once we have assigned payment to an entity, keep that entity
      # unless a journal was removed or added an institution
      clear_payment_for_changed_sponsor
      return unless dpc_payment.nil?
      return if collection?

      if sponsor.present?
        payer_sponsor = PayersService.new(sponsor).payment_sponsor
        payment_plan = payer_sponsor&.payment_configuration&.payment_plan

        update(old_payment_system: false)
        payment_records.create(payment: sponsor, payment_plan: payment_plan, resource: latest_resource)

      elsif payments.paid.where(ppr_fee_paid: false).any? && !old_system_valid_payer?
        # as the user becomes unsponsored,
        # move all LDF payments from when the user was sponsored
        # as DPC payments as unsponsored user
        payments.paid.where(ppr_fee_paid: false).each do |payment|
          payment_records.find_or_create_by(payment: payment, resource: payment.resource, active: true).update(fee_type: :dpc)
        end
      end
      reload
    end

    def recorded_payer
      return nil if dpc_payment.nil? || waiver? || user_paid_dpc?

      dpc_payment.payment
    end

    def display_payer
      info = recorded_payer if published? && recorded_payer.present?
      info ||= sponsor
      info.present? ? PayerDetailsService.new(info).details.to_h : {}
    end

    def institution_will_pay?
      tenant = latest_resource&.tenant

      # do not remove recorded institution sponsor due to sponsorship change
      return true if dpc_payment&.payment == tenant
      return false unless PayersService.new(tenant).payment_sponsor&.payment_configuration&.covers_dpc?

      if tenant&.authentication&.strategy == 'author_match'
        # get all unique ror_id associations for all authors
        rors = latest_resource.authors.includes(:affiliations).map do |auth|
          auth&.affiliations&.map { |affil| affil&.ror_id }
        end.flatten.uniq
        return rors&.intersection(tenant&.ror_ids)&.present?
      end

      true
    end

    def journal_will_pay?
      return false unless journal

      journal.will_pay?
    end

    def funder_will_pay?
      return false if latest_resource.nil?

      latest_resource.contributors.each { |contrib| return true if contrib.payment_exempted? }

      false
    end

    def funder_payment_info
      return nil unless funder_will_pay?

      latest_resource.contributors.each { |contrib| return contrib if contrib.payment_exempted? }
    end

    def waiver?
      dpc_payment&.payment_type == 'StashEngine::Waiver'
    end

    # "old_" methods for reporting purposes. Can be removed if we adjust reporting!

    def old_payment_type
      return nil unless dpc_payment

      type = dpc_payment.readable_type
      type += "-#{dpc_payment.payment_plan}" if dpc_payment&.payment_plan
      type
    end

    def old_payment_id
      return nil unless dpc_payment

      case dpc_payment.payment_type
      when 'StashEngine::Waiver'
        nil
      when 'ResourcePayment'
        dpc_payment.payment.payment_intent.presence || dpc_payment.payment.invoice_id
      when 'StashEngine::Funder'
        "funder:#{dpc_payment.payment.name}"
      when 'StashEngine::Tenant'
        dpc_payment.payment.id
      when 'StashEngine::Journal'
        dpc_payment.payment.single_issn
      end
    end

    private

    def clear_payment_for_changed_sponsor
      return if dpc_payment.nil?
      return if user_paid_dpc?

      if funder_will_pay?
        # remove existing payment for added funder
        return if dpc_payment.payment == funder_payment_info&.payer_funder
      elsif institution_will_pay?
        # remove existing payment for added institution
        return if dpc_payment.payment == latest_resource.tenant
      elsif journal_will_pay?
        # remove payment if paying journal has changed or been removed
        return if dpc_payment.payment == journal
      elsif waiver?
        return
      end

      dpc_payment.update(active: false)
      sponsored_payment_logs.each(&:destroy)
      self.last_invoiced_file_size = 0
      save
      reload
    end
  end
end
# rubocop:enable Metrics/ModuleLength
