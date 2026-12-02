class PaymentCommitmentService
  attr_reader :sponsor, :error

  def initialize(sponsor)
    @sponsor = sponsor
    @error = nil
  end

  def generate(commitment_years, options = {})
    return 'Invalid commitment years, must be 1 or 3' unless commitment_years.to_i.in?([1, 3])
    return 'Start date must be a valid date' unless options[:start_date].is_a?(Date)
    return 'ASF must be a valid number' if options[:asf].blank?
    return 'Data Publishing Charge tier is invalid' unless valid_dpc_tier?(options[:dpc_tier])
    return 'Large Data Fee size limit is incorrect' unless options[:ldf_size_limit].present?

    # make dpc and dpc carryover as number of datasets based on tier input
    start_year = options[:start_date].year
    years_to_add, aux = if options[:include_year_0]
                          [0..commitment_years.to_i, 0]
                        else
                          [1..commitment_years.to_i, 1]
                        end
    batch = SecureRandom.hex

    PaymentCommitment.transaction do
      years_to_add.each_with_index do |year, index|
        for_year = start_year + year - aux

        attrs = record_attributes(options, commitment_years, year, for_year, index)
        record = PaymentCommitment.create(attrs.merge(batch: batch))
        return record.errors.full_messages.join(', ') if record.errors.any?
      end
    end
    true
  rescue StandardError => e
    e.message
  end

  def record_attributes(options, commitment_years, year, for_year, index)
    discounts = COMMITMENT_DISCOUNTS[commitment_years.to_s]
    period_discount = year == 0 ? discounts[0] : discounts[year - 1]
    payment_config = sponsor.payment_configuration

    dpc_attributes(options, for_year).merge(
      {
        sponsor: sponsor,
        commitment_years: commitment_years,
        note: "Create year #{year} - #{for_year} of #{commitment_years} years commitment",
        year: for_year,
        year_index: year,
        start_date: options[:start_date],
        payment_plan: payment_config.payment_plan,
        asf: options[:asf],
        period_discount: period_discount,
        consortium_discount: options[:consortium_discount],
        dpc_carryover: 0,
        covers_ldf: options[:covers_ldf],
        ldf_commitment: options[:ldf],
        ldf_carryover: 0,
        ldf_size_limit: options[:ldf_size_limit],
        asf_prepaid: prepaid_asf(options[:asf_prepaid], year, options[:include_year_0]),
        prepayment_carryover: index == 0 ? options[:prepayment_carryover] : 0,
        asf_due: calculate_asf_due(options[:asf], period_discount, options[:consortium_discount])
      }
    )
  end

  def update(payment_commitment, attrs)
    attrs = attrs.to_h.symbolize_keys
    attrs = { dpc_tier: payment_commitment.dpc_tier }.merge(attrs)
    payment_commitment.assign_attributes(attrs)
    payment_commitment.assign_attributes(dpc_attributes(attrs, payment_commitment.year))

    if payment_commitment.valid?
      asf_due = calculate_asf_due(attrs[:asf].to_f, attrs[:period_discount].to_f, attrs[:consortium_discount].to_f)
      payment_commitment.asf_due = asf_due
      payment_commitment.save
    end
    payment_commitment
  end

  private

  def prepaid_asf(asf_prepaid, year, include_year_0)
    return asf_prepaid if year == 0 || (year == 1 && !include_year_0)

    0
  end

  def calculate_asf_due(asf, period_discount, consortium_discount)
    asf_due = asf
    asf_due = asf_due * (100 - period_discount) / 100.0 if period_discount
    asf_due = asf_due * (100 - consortium_discount) / 100.0 if consortium_discount

    asf_due.round
  end

  def dpc_tier_info(tier)
    ESTIMATED_DATASETS.find { |t| t[:tier] == tier.to_i }
  end

  def valid_dpc_tier?(dpc_tier)
    dpc_tier_info(dpc_tier).present?
  end

  def dpc_attributes(attrs, for_year)
    if attrs[:dpc_tier].to_i != CUSTOM_ESTIMATED_DATASETS_TIER[:tier].to_i
      tier = dpc_tier_info(attrs[:dpc_tier])
      return {
        dpc_commitment_price: tier&.[](:price),
        dpc_commitment: tier&.[](:range)&.max,
        dpc_tier: attrs[:dpc_tier]
      }
    end

    {
      dpc_commitment_price: attrs[:dpc_commitment_price],
      dpc_commitment: attrs[:dpc_commitment_price].to_f / custom_price_for_year(for_year),
      dpc_tier: attrs[:dpc_tier]
    }
  end

  def custom_price_for_year(year)
    CUSTOM_ESTIMATED_DATASETS_TIER[:prices].each do |price_tier|
      return price_tier[:price] if price_tier[:year] == year
    end
  end
end
