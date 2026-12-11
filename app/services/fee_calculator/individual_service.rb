module FeeCalculator
  class IndividualService < BaseService
    def call
      verify_new_payment_system
      verify_max_storage_size if resource
      return no_payment_required if ppr_paid_in_full

      add_individual_storage_fee
      add_storage_fee_label
      add_ppr_fee(PPR_FEE)
      add_invoice_fee
      add_ppr_discount
      @sum_options.merge(total: @sum)
    end

    def storage_fee_tiers
      INDIVIDUAL_ESTIMATED_FILES_SIZE
    end

    private

    def storage_fee_label
      PRODUCT_NAME_MAPPER[:individual_storage_fee]
    end

    def add_individual_storage_fee
      if resource.present?
        if resource.identifier.last_invoiced_file_size.to_i.zero?
          add_dataset_storage_fee
        elsif resource.identifier.waiver?
          add_storage_fee_difference
        else
          add_price_fee_difference
        end
      else
        add_storage_fee
      end
    end

    def add_price_fee_difference
      new_tier_price = price_by_range(storage_fee_tiers, resource.total_file_size)
      paid_tier_price = resource.identifier.payments.paid.sum(:amount)

      add_fee_to_total(:storage_size, [new_tier_price - paid_tier_price, 0].max)
    end

    def add_ppr_discount
      return if @sum.zero?
      return unless resource.present?
      return unless resource.identifier.payments.ppr_paid.paid.where.not(resource_id: resource.id).first&.amount == PPR_FEE
      return unless resource.identifier.payments.with_discount.paid.where.not(resource_id: resource.id).none?

      add_fee_to_total(:ppr_discount, -PPR_FEE)
      add_coupon(PPR_COUPON_ID)
    end

    def add_ppr_fee(ppr_fee)
      return unless options[:pay_ppr_fee]
      return if @sum.zero?

      # replace existing sum
      @sum = ppr_fee
      @sum_options.delete(:storage_fee)
      @sum_options[:ppr_fee] = ppr_fee
    end

    def no_payment_required
      # setting real value on storage_fee, but total to 0
      add_individual_storage_fee
      @sum_options[:storage_fee_label] = storage_fee_label
      @sum_options.merge(total: 0)
    end

    def ppr_paid_in_full
      return false if resource.blank?
      return false unless resource.is_a?(StashEngine::Resource)

      resource.hold_for_peer_review? && resource.identifier.payments.paid.where(ppr_fee_paid: false).exists?
    end
  end
end
