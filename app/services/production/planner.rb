module Production
  # Builds the weekly production plan for one delivery Friday:
  #
  #   orders → slabs per SKU → butter + ingredients (BillOfMaterials)
  #          → carried-over butter first (oldest lot first), then churn batches per base
  #          → cream, culture and buttermilk yield
  #          → schedule (cut-off, ferment, churn, flavour, deliver)
  #          → purchase list with order-by dates
  #          → warnings (capacity, late purchases, MOQ, buttermilk)
  #
  # It is deterministic: the same orders and settings always give the same plan.
  # This is the source of truth that agent proposals are validated against.
  class Planner
    Warning = Data.define(:code, :severity, :message)

    attr_reader :delivery_date, :now, :settings, :calendar, :demand, :week

    # week: the ProductionWeek being planned, so its own stock allocations are not
    # counted against it when it is re-planned.
    # buffer: extra slabs on top of orders, { "KB-50" => 3 } (proposed by the agent, approved by a human).
    def initialize(delivery_date, now: Time.current, demand: nil, week: nil, buffer: {})
      @delivery_date = delivery_date.to_date
      @now = now
      @week = week
      @buffer = buffer.to_h.transform_keys(&:to_s).select { |_, q| q.to_i.positive? }
      @settings = Settings.current
      @calendar = Calendar.new(@delivery_date)
      @demand = demand || Demand.new(@delivery_date, now:)
      @warnings = []
    end

    def call
      lines = slabs_to_make.sort_by { |sku, _| [ sku.flavour.position, -sku.size_g ] }
                           .map { |sku, qty| BillOfMaterials.for(sku, qty) }
      batches, stock = build_batches(lines)
      ingredients = build_ingredients(lines, batches)
      check_capacity(batches)
      check_slots
      check_buttermilk(batches)
      check_cutoff

      Plan.new(
        delivery_date:, generated_at: now, schedule: calendar.schedule,
        order_cutoff_at: calendar.order_cutoff_at, best_before: best_before(batches), stock:,
        carry_forward: carry_forward(batches),
        order_stats: { count: demand.orders.size, by_status: demand.status_counts },
        slots: demand.slot_loads.map { |l| slot_json(l) },
        lines:, batches:, ingredients:, warnings: @warnings, buffer: @buffer,
        totals: totals(lines, batches)
      )
    end

    private

    def slabs_to_make
      return demand.slabs if @buffer.empty?
      skus = Sku.slabs.where(code: @buffer.keys).index_by(&:code)
      @buffer.each_with_object(demand.slabs.dup) do |(code, qty), acc|
        sku = skus[code] or raise ArgumentError, "buffer SKU #{code} is not a slab"
        acc[sku] += qty.to_i
      end
    end

    def build_batches(lines)
      per_churn = settings.raw_butter_per_churn_g
      needs = Flavour::BASES.to_h { |base| [ base, lines.select { |l| l.sku.flavour.base == base }.sum(BigDecimal(0), &:butter_g) ] }
      available = ButterStock.available_for(delivery_date, flavour_on: calendar.date_for(:flavour), except_week: week)
      allocation = ButterStock.allocate(needs, available, per_churn:)

      batches = Flavour::BASES.map do |base|
        uses = allocation[:uses][base]
        from_stock = uses.sum(BigDecimal(0), &:grams)
        to_churn = needs[base] - from_stock
        churns = to_churn.positive? ? (to_churn / per_churn).ceil : 0
        raw = per_churn * churns
        {
          base:, flavours: lines.select { |l| l.sku.flavour.base == base }.map { |l| l.sku.flavour.code }.uniq,
          butter_needed_g: needs[base], stock_used_g: from_stock, stock_uses: uses,
          churns:, raw_butter_g: raw, leftover_g: raw - to_churn,
          cream_g: settings.cream_per_churn_g * churns,
          culture_g: settings.culture_per_churn_g * churns,
          buttermilk_ml: settings.buttermilk_per_churn_ml * churns
        }
      end
      [ batches, stock_rows(available, batches) ]
    end

    def stock_rows(available, batches)
      used = Hash.new(BigDecimal(0))
      batches.flat_map { |b| b[:stock_uses] }.each { |u| used[u.lot] += u.grams }
      next_flavour_day = calendar.date_for(:flavour) + 7
      available.map do |a|
        left = a.available_g - used[a.lot]
        if left.positive? && a.lot.usable_until < next_flavour_day
          @warnings << Warning.new(code: "butter_expiring", severity: "medium",
            message: "#{a.lot.source_label}: #{left.to_f.round} g of raw butter is usable until " \
                     "#{a.lot.usable_until.strftime('%a %-d %b')} and is not needed this week. Use it or it will be wasted.")
        end
        { lot_id: a.lot.id, source: a.lot.source_label, churned_on: a.lot.churned_on, usable_until: a.lot.usable_until,
          available_g: a.available_g, used_g: used[a.lot], remaining_g: left }
      end
    end

    # Slabs made from carried-over butter keep that butter's churn date for shelf life.
    def best_before(batches)
      dates = batches.flat_map { |b| b[:stock_uses].map { |u| u.lot.churned_on } }
      dates << calendar.date_for(:churn) if batches.any? { |b| b[:churns].positive? }
      dates.empty? ? calendar.best_before : dates.min + settings.shelf_life_days
    end

    def carry_forward(batches)
      grams = batches.sum(BigDecimal(0)) { |b| b[:leftover_g] }
      { grams:, churned_on: calendar.date_for(:churn), usable_until: calendar.date_for(:churn) + settings.leftover_usable_days }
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
      order_by = Calendar.order_by(needed_on, ing.supplier.lead_time_days, weekends: ing.supplier.delivers_weekends)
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
      return if calendar.accepting_orders?(now) || now.to_date > delivery_date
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
        stock_used_g: batches.sum(BigDecimal(0)) { |b| b[:stock_used_g] },
        leftover_g: batches.sum(BigDecimal(0)) { |b| b[:leftover_g] },
        churns: batches.sum { |b| b[:churns] },
        cream_g: batches.sum(BigDecimal(0)) { |b| b[:cream_g] },
        buttermilk_yield_ml: batches.sum(BigDecimal(0)) { |b| b[:buttermilk_ml] },
        buttermilk_ordered_units: demand.buttermilk_units
      }
    end
  end
end
