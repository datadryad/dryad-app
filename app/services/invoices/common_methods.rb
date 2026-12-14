module Invoices
  module CommonMethods

    private

    def custom_price_for_year(year)
      CUSTOM_ESTIMATED_DATASETS_TIER[:prices].each do |price_tier|
        return price_tier[:price] if price_tier[:year] == year
      end
    end

    def is_custom_tier?(dpc_tier)
      dpc_tier.to_i == CUSTOM_ESTIMATED_DATASETS_TIER[:tier].to_i
    end

    def formatted_amount(amount)
      return 'N/A' if amount.blank? || amount.zero?

      precision = amount == amount.to_i ? 0 : 2
      number_to_currency amount, precision: precision
    end

    def percent(amount)
      "#{amount}%"
    end

    def tier_by_price(tier_definition, price)
      sorted = tier_definition.sort_by { |dataset| -dataset[:price] }
      sorted.find { |dataset| dataset[:price] <= price }
    end
  end
end
