module Production
  # Capacity is checked BEFORE an order is confirmed (the original sheet only
  # closed a date after it was already oversold). Two limits:
  #   1. the slot's capacity in slab-equivalents (50 g = 1, 25 g = 0.5), across every channel;
  #   2. the week's churn capacity: butter needed ≤ max churns × yield + carried-over butter.
  class Capacity
    Result = Data.define(:slot_used, :slot_capacity, :week_butter_g, :week_limit_g, :errors) do
      def ok? = errors.empty?
      def slot_remaining = slot_capacity - slot_used
    end

    def self.slab_equivalents(slabs) = slabs.sum { |sku, q| q * sku.size_g / BigDecimal(50) }

    def self.butter_g(slabs) = slabs.sum(BigDecimal(0)) { |sku, q| BillOfMaterials.for(sku, q).butter_g }

    # slabs: { slab Sku => quantity } for the new order.
    def self.check(slot:, slabs:, now: Time.current, except_order: nil)
      settings = Settings.current
      friday = slot.delivery_friday
      demand = Demand.new(friday, now:)
      orders = demand.orders.reject { |o| except_order && o.id == except_order.id }
      slot_orders = orders.select { |o| o.delivery_slot_id == slot.id }

      existing_slot = slab_equivalents(slot_orders.flat_map(&:line_items).flat_map { |li| li.slab_requirements.to_a })
      new_eq = slab_equivalents(slabs)
      week_existing = butter_g(orders.flat_map(&:line_items).each_with_object(Hash.new(0)) { |li, h| li.slab_requirements.each { |s, q| h[s] += q } })
      calendar = Calendar.new(friday)
      stock = ButterStock.available_for(friday, flavour_on: calendar.date_for(:flavour)).sum(BigDecimal(0), &:available_g)
      limit = settings.raw_butter_per_churn_g * settings.max_churns_per_week + stock
      week_after = week_existing + butter_g(slabs)

      errors = []
      if existing_slot + new_eq > slot.capacity_slabs
        errors << "#{slot.label} is full: #{fmt(existing_slot)} of #{slot.capacity_slabs} slabs booked, this order needs #{fmt(new_eq)}"
      end
      if week_after > limit
        errors << "The #{friday.strftime('%-d %b')} production run is at its churn limit (#{(week_after / 1000).round(1)} kg of #{(limit / 1000).round(1)} kg butter)"
      end
      Result.new(slot_used: existing_slot + new_eq, slot_capacity: slot.capacity_slabs, week_butter_g: week_after, week_limit_g: limit, errors:)
    end

    def self.fmt(v) = v.to_f.round(1).to_s.sub(/\.0\z/, "")
  end
end
