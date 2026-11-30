module Pricing
  # Prices a basket: subtotal from SKU prices, promo on items, delivery fee on top.
  #   total = subtotal − discount + delivery
  # The free-delivery threshold uses the subtotal before discount, as the original did.
  class Quote
    Line = Data.define(:sku, :quantity, :unit_price_cents, :components)
    Result = Data.define(:lines, :subtotal_cents, :discount_cents, :delivery_fee_cents, :total_cents, :promo, :delivery, :errors) do
      def ok? = errors.empty?
    end

    # items: [ { sku: Sku or code, quantity:, components: { "KB-50" => 2, ... } (boxes only) } ]
    def self.call(items:, postcode:, fulfilment: "delivery", promo_code: nil, email: nil, on: Date.current, except_order: nil)
      errors = []
      lines = items.filter_map do |item|
        sku = item[:sku].is_a?(Sku) ? item[:sku] : Sku.find_by(code: item[:sku].to_s)
        qty = item[:quantity].to_i
        unless sku
          errors << "Unknown product #{item[:sku]}"
          next
        end
        unless qty.positive?
          errors << "#{sku.name}: quantity must be at least 1"
          next
        end
        components = (item[:components] || {}).to_h.select { |_, q| q.to_i.positive? }
        if sku.box?
          total = components.values.sum(&:to_i)
          errors << "#{sku.name}: choose exactly #{sku.box_size} slabs (got #{total})" unless total == sku.box_size
        end
        Line.new(sku:, quantity: qty, unit_price_cents: sku.price_cents, components:)
      end
      errors << "Add at least one product" if lines.empty? && errors.empty?

      subtotal = lines.sum { |l| l.unit_price_cents * l.quantity }
      promo = PromoCheck.call(code: promo_code, email:, subtotal_cents: subtotal, on:, except_order:)
      errors << promo.error unless promo.ok?
      delivery = DeliveryFee.call(postcode:, subtotal_cents: subtotal, fulfilment:)
      total = subtotal - promo.discount_cents + delivery.fee_cents

      Result.new(lines:, subtotal_cents: subtotal, discount_cents: promo.discount_cents, delivery_fee_cents: delivery.fee_cents,
                 total_cents: total, promo: promo.promo, delivery:, errors:)
    end
  end
end
