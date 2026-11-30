module Production
  # Works backwards from orders to slabs: every producible order for the week's
  # slots is expanded (packs → fixed contents, boxes → the flavours the customer
  # chose) into slab SKUs.
  class Demand
    SlotLoad = Data.define(:slot, :orders, :slabs)

    attr_reader :delivery_date, :now

    def initialize(delivery_date, now: Time.current, count_pending: Settings.current.count_pending_orders)
      @delivery_date = delivery_date
      @now = now
      @count_pending = count_pending
    end

    def orders
      @orders ||= Order.for_delivery_date(delivery_date)
                       .producible(count_pending: @count_pending, now:)
                       .includes(:delivery_slot, line_items: [ { sku: { components: :component_sku } }, { components: :sku } ])
                       .to_a
    end

    # { slab Sku => quantity }
    def slabs
      @slabs ||= orders.flat_map(&:line_items).each_with_object(Hash.new(0)) do |li, acc|
        li.slab_requirements.each { |sku, q| acc[sku] += q }
      end
    end

    def buttermilk_units
      orders.flat_map(&:line_items).select { |li| li.sku.beverage? }.sum(&:quantity)
    end

    # Slab-equivalents (50 g = 1) per slot, for capacity checks.
    def slot_loads
      orders.group_by(&:delivery_slot).map do |slot, slot_orders|
        eq = slot_orders.flat_map(&:line_items).sum do |li|
          li.slab_requirements.sum { |sku, q| q * sku.size_g / BigDecimal(50) }
        end
        SlotLoad.new(slot:, orders: slot_orders.size, slabs: eq)
      end.sort_by { |l| [ l.slot.date, l.slot.kind ] }
    end

    def status_counts = orders.map(&:status).tally
  end
end
