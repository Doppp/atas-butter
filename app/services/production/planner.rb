module Production
  # Builds the weekly production plan for one delivery Friday:
  #
  #   orders → slabs per SKU → butter + ingredients (BillOfMaterials)
  #          → churn batches per base (salted / unsalted)
  #          → cream, culture and buttermilk yield
  #          → schedule (cut-off, ferment, churn, flavour, deliver)
  #          → purchase list with order-by dates
  #          → warnings (capacity, late purchases, MOQ, buttermilk)
  #
  # It is deterministic: the same orders and settings always give the same plan.
  # This is the source of truth that agent proposals are validated against.
  class Planner
    Warning = Data.define(:code, :severity, :message)

    attr_reader :delivery_date, :now, :settings, :calendar, :demand

    def initialize(delivery_date, now: Time.current, demand: nil)
      @delivery_date = delivery_date.to_date
      @now = now
      @settings = Settings.current
      @calendar = Calendar.new(@delivery_date)
      @demand = demand || Demand.new(@delivery_date, now:)
      @warnings = []
    end

    def call
      lines = demand.slabs.sort_by { |sku, _| [ sku.flavour.position, -sku.size_g ] }
                    .map { |sku, qty| BillOfMaterials.for(sku, qty) }
      batches = build_batches(lines)
      ingredients = build_ingredients(lines, batches)
      check_capacity(batches)
      check_slots
      check_buttermilk(batches)
      check_cutoff

      Plan.new(
        delivery_date:, generated_at: now, schedule: calendar.schedule,
        order_cutoff_at: calendar.order_cutoff_at, best_before: calendar.best_before,
        order_stats: { count: demand.orders.size, by_status: demand.status_counts },
        slots: demand.slot_loads.map { |l| slot_json(l) },
        lines:, batches:, ingredients:, warnings: @warnings,
        totals: totals(lines, batches)
      )
    end

    private

    def build_batches(lines)
      Flavour::BASES.map do |base|
        base_lines = lines.select { |l| l.sku.flavour.base == base }
        needed = base_lines.sum(BigDecimal(0), &:butter_g)
        churns = needed.zero? ? 0 : (needed / settings.raw_butter_per_churn_g).ceil
        raw = settings.raw_butter_per_churn_g * churns
        {
          base:, flavours: base_lines.map { |l| l.sku.flavour.code }.uniq,
          butter_needed_g: needed, churns:, raw_butter_g: raw, leftover_g: raw - needed,
          cream_g: settings.cream_per_churn_g * churns,
          culture_g: settings.culture_per_churn_g * churns,
          buttermilk_ml: settings.buttermilk_per_churn_ml * churns
        }
      end
    end

    def build_ingredients(lines, batches)
      required = Hash.new(BigDecimal(0))
      lines.each { |l| l.ingredients.each { |ing, amt| required[ing] += amt } }
      churns = batches.sum { |b| b[:churns] }
      by_key = Ingredient.includes(:supplier).index_by(&:key)
      required[by_key.fetch("cream")] += settings.cream_per_churn_g * churns if by_key["cream"] && churns.positive?
      required[by_key.fetch("culture")] += settings.culture_per_churn_g * churns if by_key["culture"] && churns.positive?

      rows = required.map { |ing, qty| purchase_row(ing, qty) }.sort_by { |r| [ r[:needed_on], r[:name] ] }
      check_moq(rows)
      rows
    end

    def purchase_row(ing, qty)
      shortfall = [ qty - ing.on_hand, 0 ].max
      packs = shortfall.zero? ? 0 : (shortfall / ing.pack_size).ceil
      needed_on = calendar.date_for(ing.needed_at)
      order_by = Calendar.order_by(needed_on, ing.supplier.lead_time_days)
      cutoff = Time.zone.parse("#{order_by} #{ing.supplier.order_cutoff}")
      late = packs.positive? && now > cutoff
      if late
        @warnings << Warning.new(code: "late_purchase", severity: "high",
          message: "#{ing.name}: order by #{order_by.strftime('%a %-d %b')} #{ing.supplier.order_cutoff} " \
                   "(#{ing.supplier.lead_time_days}-day lead time) to have it for #{needed_on.strftime('%a %-d %b')}; that time has passed.")
      end
      {
        key: ing.key, name: ing.name, unit: ing.unit, stage: ing.needed_at,
        required: qty, on_hand: ing.on_hand, shortfall:, packs:, pack_label: ing.pack_label,
        order_qty: packs * ing.pack_size, cost_cents: packs * ing.pack_price_cents,
        supplier: ing.supplier.name, supplier_key: ing.supplier.key, min_order_cents: ing.supplier.min_order_cents,
        needed_on:, order_by:, late:
      }
    end

    def check_moq(rows)
      rows.group_by { |r| r[:supplier_key] }.each_value do |rs|
        moq = rs.first[:min_order_cents]
        spend = rs.sum { |r| r[:cost_cents] }
        next unless moq.positive? && spend.positive? && spend < moq
        @warnings << Warning.new(code: "below_moq", severity: "medium",
          message: "#{rs.first[:supplier]}: order is $#{format('%.2f', spend / 100.0)}, below the $#{format('%.2f', moq / 100.0)} minimum. " \
                   "Top up with stock for next week or combine orders.")
      end
    end

    def check_capacity(batches)
      churns = batches.sum { |b| b[:churns] }
      return if churns <= settings.max_churns_per_week
      @warnings << Warning.new(code: "over_churn_capacity", severity: "high",
        message: "Needs #{churns} churns; the weekly maximum is #{settings.max_churns_per_week}. " \
                 "Move orders to the next Friday or add a churn day.")
    end

    def check_slots
      demand.slot_loads.each do |l|
        next if l.slabs <= l.slot.capacity_slabs
        @warnings << Warning.new(code: "slot_over_capacity", severity: "high",
          message: "#{l.slot.label}: #{l.slabs.to_f.round(1)} slab-equivalents booked against a capacity of #{l.slot.capacity_slabs}.")
      end
    end

    def check_buttermilk(batches)
      demand_ml = demand.buttermilk_units * 1000
      supply_ml = batches.sum { |b| b[:buttermilk_ml] }
      return if demand_ml <= supply_ml
      @warnings << Warning.new(code: "buttermilk_short", severity: "medium",
        message: "Buttermilk: #{demand_ml / 1000} L ordered, but this week's churns yield about #{(supply_ml / 1000).round(1)} L.")
    end

    def check_cutoff
      return if calendar.accepting_orders?(now)
      @warnings << Warning.new(code: "after_cutoff", severity: "info",
        message: "The order cut-off (#{calendar.order_cutoff_at.strftime('%a %-d %b %H:%M')}) has passed; this plan covers production in progress.")
    end

    def slot_json(l)
      { id: l.slot.id, label: l.slot.label, kind: l.slot.kind, orders: l.orders, slabs: l.slabs, capacity: l.slot.capacity_slabs }
    end

    def totals(lines, batches)
      {
        slabs: lines.sum(&:quantity),
        butter_g: lines.sum(BigDecimal(0), &:butter_g),
        churns: batches.sum { |b| b[:churns] },
        cream_g: batches.sum(BigDecimal(0)) { |b| b[:cream_g] },
        buttermilk_yield_ml: batches.sum(BigDecimal(0)) { |b| b[:buttermilk_ml] },
        buttermilk_ordered_units: demand.buttermilk_units
      }
    end
  end
end
