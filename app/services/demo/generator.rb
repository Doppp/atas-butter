module Demo
  # Deterministic synthetic data shaped by the Phase 1 aggregates
  # (docs/original-system.md §4). Nothing here comes from real customer records.
  #
  #   - weekly Friday runs: one delivery slot (14:00–19:00) and one pickup slot (13:00–18:00)
  #   - volume ramps from ~18 to ~40 orders a week, with a December uplift
  #   - flavour mix: Kombu 32%, Smoked 20%, Mala 13%, Salted 13%, Gula Melaka 12%, Yuzu 10%, Unsalted 2%
  #   - basket sizes and pack/box share from the Shopify era; about half the orders are pickups
  #   - ~2% cancelled and ~1% expired; ~12% use a promo
  #   - past weeks are approved and done, so leftover butter flows between them
  #
  # Orders go through Orders::Place, so prices, promos and capacity follow the real rules.
  # A few problems are planted on purpose for the anomaly agent (see #plant_anomalies).
  class Generator
    FLAVOUR_WEIGHTS = { "KB" => 32, "SM" => 20, "ML" => 13, "SA" => 13, "GU" => 12, "YZ" => 10, "US" => 2 }.freeze
    LINE_KIND_WEIGHTS = { slab50: 58, slab25: 16, "TP" => 8, "ABB" => 7, "PP" => 4, "OF" => 3, "BM" => 2, "CR" => 1.5, "BAG" => 0.5 }.freeze
    LINES_PER_ORDER = { 1 => 39, 2 => 24, 3 => 19, 4 => 11, 5 => 5, 6 => 2 }.freeze
    FIRST = %w[Aiden Bryan Chloe Darren Elaine Farah Gavin Hui\ Min Irfan Jasmine Kai\ Wen Lydia Marcus Nadia Owen Priya
               Qi\ Hao Rachel Sean Tanya Umar Vanessa Wei\ Jie Xin\ Yi Yusof Zara Amelia Benjamin Cheryl Desmond].freeze
    LAST = %w[Tan Lim Lee Ng Ong Wong Goh Chua Koh Teo Ho Chan Yeo Sim Low Kumar Rahman Pillai Nair Fernandez].freeze
    PREFIXES = %w[01 03 07 08 10 11 12 13 15 16 18 20 21 23 24 26 27 28 30 31 33 35 38 39 40 42 43 46 47 50 52 53 55 56 57 59 60 64 65 67 68 73 75 76 79 82].freeze

    attr_reader :stats

    def self.call(**) = new(**).call

    def initialize(seed: 2023, today: Date.current, past_weeks: 8, future_weeks: 2, with_agent: true)
      @rng = Random.new(seed)
      @seed = seed
      @with_agent = with_agent
      @today = today
      @now = Time.zone.parse("#{today} 09:00")
      @past_weeks = past_weeks
      @future_weeks = future_weeks
      @stats = Hash.new(0)
    end

    def call
      reset!
      Catalog::Loader.call
      @customers = build_customers(420)
      SORRY_GUESTS.each { |email| Promo.find_by!(code: "SORRY20").eligibilities.find_or_create_by!(email:) }
      fridays.each { |friday| generate_week(friday) }
      plant_anomalies
      plan_weeks
      seed_agent_history if @with_agent
      self
    end

    SORRY_GUESTS = %w[aiden.tan.demo@example.com farah.ho.demo@example.com].freeze

    def fridays
      current = Production::Calendar.delivery_friday_for(@today)
      ((-@past_weeks)..@future_weeks).map { |i| current + (7 * i) }
    end

    private

    # Remove all demo data (orders, customers, slots, production), keeping the catalog.
    def reset!
      ApplicationRecord.transaction do
        demo_models.each(&:delete_all)
      end
    end

    def demo_models
      # Agent tables are added in later steps; delete children before parents.
      [ Proposal, AgentRun, Message, Anomaly ] + %w[EvalRun].filter_map(&:safe_constantize) +
        [ ButterAllocation, ButterLot, ProductionWeek, LineItemComponent, LineItem, Order, ImportBatch,
          DeliverySlot, PromoEligibility, Customer ]
    end

    def build_customers(n)
      # Fictional names, example.com emails, and +65 0000 numbers (no real SG number starts with 0).
      Array.new(n) do |i|
        first, last = FIRST[i % FIRST.size], LAST[(i * 7 + i / FIRST.size) % LAST.size]
        handle = "#{first.downcase.delete(' ')}.#{last.downcase}"
        { name: "#{first} #{last}", email: i < FIRST.size ? "#{handle}.demo@example.com" : "#{handle}#{i}.demo@example.com",
          phone: format("+65 0000 %04d", i), postcode: "#{PREFIXES[@rng.rand(PREFIXES.size)]}#{format('%04d', @rng.rand(10_000))}" }
      end
    end

    def slots_for(friday)
      {
        "delivery" => DeliverySlot.find_or_create_by!(date: friday, kind: "delivery", window: "14:00-19:00") { |s| s.capacity_slabs = 250 },
        "pickup" => DeliverySlot.find_or_create_by!(date: friday, kind: "pickup", window: "13:00-18:00") { |s| s.capacity_slabs = 120 }
      }
    end

    def generate_week(friday)
      slots = slots_for(friday)
      cal = Production::Calendar.new(friday)
      window_start = cal.order_cutoff_at - 7.days
      window_end = [ cal.order_cutoff_at - 1.hour, @now ].min
      return if window_end <= window_start

      weeks_from_start = (friday - fridays.first).to_i / 7
      volume = 18 + (weeks_from_start * 2.6)
      volume *= 1.35 if friday.month == 12
      share_of_window = (window_end - window_start) / 7.days
      count = (volume * share_of_window * (0.9 + @rng.rand * 0.2)).round

      times = Array.new(count) { window_start + (@rng.rand * (window_end - window_start)) }.sort
      times.each { |t| place_random(slots, t, friday) }
    end

    def place_random(slots, placed_at, friday)
      customer = pick_customer
      kind = @rng.rand < 0.5 ? "pickup" : "delivery"
      promo = @rng.rand < 0.12 ? %w[ONEYEAR WELCOME10].sample(random: @rng) : nil
      result = place(customer:, slot: slots[kind], items: random_items, placed_at:, promo_code: promo,
                     status: status_for(placed_at, friday))
      result = place(customer:, slot: slots[kind], items: random_items, placed_at:, status: status_for(placed_at, friday)) if !result.ok? && promo
      @stats[result.ok? ? :orders : :rejected] += 1
      result
    end

    def place(customer:, slot:, items:, placed_at:, status:, promo_code: nil, channel: "shopify", override_reason: nil)
      r = Orders::Place.call(customer: customer.slice(:name, :email, :phone), slot:, items:, channel:,
                             postcode: customer[:postcode], promo_code:, status: "pending_payment",
                             placed_at:, override_reason:)
      return r unless r.ok?
      finalise_status(r.order, status, placed_at)
      r
    end

    # Orders are placed as pending (as in the real flow), then paid / cancelled / expired.
    def finalise_status(order, status, placed_at)
      case status
      when "paid" then order.update!(status: "paid", paid_at: placed_at + (@rng.rand * 20).hours)
      when "cancelled", "expired" then order.update!(status:)
      end
    end

    def status_for(placed_at, friday)
      roll = @rng.rand
      return "cancelled" if roll < 0.02
      return "expired" if roll < 0.03 && friday < @today
      return "pending_payment" if placed_at > @now - 30.hours   # still within the PayNow window
      "paid"
    end

    def pick_customer
      # ~8% of orders come from a small group of regulars (repeat-customer pattern from §4.1).
      @rng.rand < 0.08 ? @customers[@rng.rand(25)] : @customers[@rng.rand(@customers.size)]
    end

    def random_items
      lines = weighted(LINES_PER_ORDER)
      # Every order has butter in it; extras (bags, buttermilk) only ride along.
      Array.new(lines) { |i| i.zero? ? random_butter_line : random_line }.group_by { |l| [ l[:sku], l[:components] ] }.map do |(sku, components), ls|
        { sku:, quantity: ls.sum { |l| l[:quantity] }, components: }.compact
      end
    end

    def random_butter_line
      line = random_line
      line = random_line while %w[BM CR BAG].include?(line[:sku])
      line
    end

    def random_line
      case (kind = weighted(LINE_KIND_WEIGHTS))
      when :slab50 then { sku: "#{weighted(FLAVOUR_WEIGHTS)}-50", quantity: 1 + geometric(0.45) }
      when :slab25 then { sku: "#{weighted(FLAVOUR_WEIGHTS)}-25", quantity: 1 + geometric(0.35) }
      when "ABB" then { sku: "ABB", quantity: 1, components: Array.new(3) { "#{weighted(FLAVOUR_WEIGHTS)}-50" }.tally }
      else { sku: kind, quantity: @rng.rand < 0.85 ? 1 : 2 }
      end
    end

    # Known problems for the anomaly agent to find. Each mirrors a real failure of the original sheet.
    def plant_anomalies
      friday = fridays[@past_weeks + 1] # next week's run (orders still coming in)
      slots = slots_for(friday)
      cal = Production::Calendar.new(friday)
      base = [ cal.order_cutoff_at - 6.days, @now - 4.days ].min

      # 1. Duplicate order: same customer, same basket, same slot, three minutes apart.
      dup = @customers[40]
      items = [ { sku: "KB-50", quantity: 2 }, { sku: "SM-50", quantity: 1 } ]
      2.times { |i| place(customer: dup, slot: slots["delivery"], items:, placed_at: base + i * 3.minutes, status: "paid") }

      # 2. Unpaid past the PayNow deadline (original: "by D+1 or your order may be voided").
      2.times do |i|
        place(customer: @customers[60 + i], slot: slots["pickup"], items: [ { sku: "TP", quantity: 1 } ],
              placed_at: @now - (3 + i).days, status: "pending_payment")
      end

      # 3. Unusual quantity: far outside the normal 1–4 slabs per line.
      place(customer: @customers[80], slot: slots["delivery"], items: [ { sku: "KB-50", quantity: 36 } ], placed_at: base + 1.day, status: "paid")

      # 4. Postcode that cannot be a Singapore address (5 digits) on a delivery order.
      bad = @customers[90].merge(postcode: "52011")
      place(customer: bad, slot: slots["delivery"], items: [ { sku: "PP", quantity: 1 } ], placed_at: base + 2.days, status: "paid")

      # 5. One-per-customer promo used twice: Shopify applied it, so the import bypassed our check.
      promo_twice(@customers[100], slots["pickup"], base)

      # 6. B2B order pushed over the pickup slot's capacity with an override (sized to overshoot by ~10).
      room = Production::Capacity.check(slot: slots["pickup"], slabs: {}).slot_remaining.to_i
      sa = [ (room + 10) * 3 / 5, 20 ].max
      place(customer: { name: "Kopi & Co.", email: "orders@kopi-and-co.example.com", postcode: "238823" },
            slot: slots["pickup"], items: [ { sku: "SA-50", quantity: sa }, { sku: "KB-50", quantity: [ room + 10 - sa, 20 ].max } ], placed_at: base + 3.days,
            status: "paid", channel: "b2b", override_reason: "Standing cafe order; agreed before the slot filled")
      @stats[:planted_kinds] = 6
    end

    def promo_twice(customer, slot, base)
      promo = Promo.find_by!(code: "WELCOME10")
      2.times do |i|
        r = place(customer:, slot:, items: [ { sku: "GU-50", quantity: 2 } ], placed_at: base + (i * 2).hours, status: "paid")
        next unless r.ok?
        r.order.update!(promo:, promo_code: promo.code, discount_cents: 200, total_cents: r.order.total_cents - 200)
      end
    end

    # Past weeks: approved (stock moves forward) and done. This week: in production. Future: draft plans.
    def plan_weeks
      fridays.each do |friday|
        week = ProductionWeek.for(friday)
        cal = Production::Calendar.new(friday)
        if friday < @today || cal.order_cutoff_at < @now
          week.approve!(by: "Demo data", now: [ cal.order_cutoff_at + 1.minute, @now ].min)
          week.update!(status: friday < @today ? "done" : "in_production")
        else
          week.save!
          week.refresh!(now: @now)
        end
      end
    end

    ISSUES = [
      "Hi, my butter arrived quite soft this afternoon. Is it still OK to eat? Can I get a refund?",
      "The driver couldn't find my unit and left. Can you redeliver tomorrow?",
      "One of my slabs was missing from the box (I ordered Kombu, Smoked and Yuzu but only got two)."
    ].freeze

    # Agent activity, so the runs log, approvals queue and success rate have history.
    # Runs use the configured fault rate, so some retries and fallbacks show up.
    def seed_agent_history
      provider = Agent::MockProvider.new(fault_rate: Agent.config[:fault_rate], seed: @seed, simulate_latency: false)
      runner = Agent::Runner.new(provider:, sleeper: ->(_) { })
      past, upcoming = fridays[@past_weeks - 1], fridays[@past_weeks + 1]

      # Order confirmations for recent orders: mostly approved, one rejected with a reason.
      recent = Order.for_delivery_date(fridays[@past_weeks]).where(status: %w[paid pending_payment]).order(:placed_at).limit(14)
      recent.each_with_index do |order, i|
        run = runner.run(:customer_message, order, kind: "confirmation")
        backdate(run, order.placed_at + 4.minutes)
        proposal = run.proposals.first or next
        if i == 3
          Agent::Decision.reject!(proposal, by: "Ops (demo)", reason: "Customer asked to pay by bank transfer; sent a custom note instead.")
        else
          Agent::Decision.approve!(proposal, by: "Ops (demo)")
        end
        # Approved a few minutes after drafting, so the outbox shows realistic send times.
        decided = order.placed_at + (10 + 7 * i).minutes
        proposal.reload.update_columns(decided_at: decided)
        message = proposal.subject
        message.update_columns(created_at: order.placed_at + 4.minutes, updated_at: decided,
                               sent_at: (decided if message.sent_at)) if message.is_a?(Message)
      end

      # Customer issues from last week's deliveries, with replies drafted.
      Order.for_delivery_date(past).where(status: "paid", fulfilment: "delivery").order(:id).limit(ISSUES.size).each_with_index do |order, i|
        inbound = Message.create!(order:, direction: "inbound", kind: "customer_issue", status: "received", body: ISSUES[i],
                                  created_at: Time.zone.parse("#{past} 19:30") + i.hours)
        runner.run(:customer_message, order, kind: "delivery_issue_reply", in_reply_to_id: inbound.id)
      end

      # Next week's production plan and anomaly scan, waiting for approval.
      runner.run(:production_plan, ProductionWeek.find_by!(delivery_date: upcoming))
      runner.run(:anomaly_scan, ProductionWeek.find_by!(delivery_date: upcoming))
      @stats[:agent_runs] = AgentRun.count
    end

    def backdate(run, at)
      run.update_columns(created_at: at, started_at: at, finished_at: at + (run.latency_ms.to_i / 1000.0).seconds)
      run.proposals.update_all(created_at: at)
    end

    def weighted(weights)
      total = weights.values.sum
      r = @rng.rand * total
      weights.each { |k, w| return k if (r -= w) <= 0 }
      weights.keys.last
    end

    def geometric(p)
      n = 0
      n += 1 while @rng.rand < p && n < 6
      n
    end
  end
end
