module Pricing
  # Validates and applies a promo code.
  # Fixes from the original Promo tab:
  #   - explicit discount type (percent / fixed), no sign convention;
  #   - per-customer and global caps count orders from every channel;
  #   - one canonical code (no "BOUSS23" vs "BFSSS23" mismatch), no hardcoded codes;
  #   - the discount applies to items only, never to delivery.
  class PromoCheck
    Result = Data.define(:promo, :discount_cents, :error) do
      def ok? = error.nil?
    end

    COUNTED = %w[pending_payment paid].freeze

    def self.call(code:, email:, subtotal_cents:, on: Date.current, except_order: nil)
      code = code.to_s.strip.upcase
      return Result.new(promo: nil, discount_cents: 0, error: nil) if code.empty?

      promo = Promo.find_by(code:)
      return fail(nil, "Unknown promo code #{code}") unless promo
      return fail(promo, "#{code} is not active yet") if promo.starts_on && on < promo.starts_on
      return fail(promo, "#{code} expired on #{promo.ends_on.strftime('%-d %b %Y')}") if promo.ends_on && on > promo.ends_on

      email = email.to_s.strip.downcase
      if promo.whitelist_only && !promo.eligibilities.exists?(email:)
        return fail(promo, "#{code} is not available for this customer")
      end

      used = promo.orders.where(status: COUNTED)
      used = used.where.not(id: except_order.id) if except_order&.persisted?
      if promo.per_customer_limit && used.joins(:customer).where(customers: { email: }).count >= promo.per_customer_limit
        return fail(promo, "#{code} has already been used by this customer")
      end
      return fail(promo, "#{code} has reached its usage limit") if promo.max_redemptions && used.count >= promo.max_redemptions

      discount = promo.discount_type == "percent" ? (subtotal_cents * promo.percent_off / 100).round : promo.amount_off_cents
      Result.new(promo:, discount_cents: [ discount, subtotal_cents ].min, error: nil)
    end

    def self.fail(promo, error) = Result.new(promo:, discount_cents: 0, error:)
  end
end
