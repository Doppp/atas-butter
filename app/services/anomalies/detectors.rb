module Anomalies
  # Deterministic checks for one production week. These are the source of truth:
  # the agent's anomaly claims are verified against them, and anything the agent
  # misses is added from them. Each kind maps to a failure of the original sheet.
  class Detectors
    Finding = Data.define(:kind, :severity, :order_numbers, :summary, :action, :fingerprint, :subject)

    UNUSUAL_LINE_QTY = 20
    DUPLICATE_WINDOW = 30.minutes

    def self.for_week(friday, now: Time.current) = new(friday, now:).findings

    def initialize(friday, now: Time.current)
      @friday = friday
      @now = now
      @orders = Order.for_delivery_date(friday).includes(:customer, :delivery_slot, :promo, line_items: [ :sku, :components ]).to_a
    end

    def findings
      @findings ||= over_capacity + duplicates + unpaid + promo_misuse + unusual_quantity + postcode_mismatch
    end

    # Does a claim of `kind` about these orders hold?
    def verify(kind, order_numbers)
      findings.any? { |f| f.kind == kind.to_s && (order_numbers.to_a - f.order_numbers).empty? && (order_numbers.to_a & f.order_numbers).any? } ||
        (kind.to_s == "over_capacity" && findings.any? { |f| f.kind == "over_capacity" })
    end

    private

    def live = @orders.reject { |o| o.cancelled? || o.expired? || o.refunded? }

    def over_capacity
      Production::Demand.new(@friday, now: @now).slot_loads.select { |l| l.slabs > l.slot.capacity_slabs }.map do |l|
        numbers = live.select { |o| o.delivery_slot_id == l.slot.id }.map(&:number)
        Finding.new(kind: "over_capacity", severity: "high", order_numbers: numbers, subject: l.slot,
                    summary: "#{l.slot.label} has #{l.slabs.to_f.round(1)} slab-equivalents booked against #{l.slot.capacity_slabs}.",
                    action: "review", fingerprint: "over_capacity:slot:#{l.slot.id}")
      end
    end

    def duplicates
      live.group_by { |o| [ o.customer_id, o.delivery_slot_id, basket(o) ] }.values.select { |os| os.size > 1 }.flat_map do |os|
        os.sort_by(&:placed_at).each_cons(2).filter_map do |a, b|
          next unless b.placed_at - a.placed_at <= DUPLICATE_WINDOW
          Finding.new(kind: "duplicate_order", severity: "high", order_numbers: [ a.number, b.number ], subject: b,
                      summary: "#{b.number} repeats #{a.number} (same customer, slot and items, #{((b.placed_at - a.placed_at) / 60).round} min apart).",
                      action: "cancel_order", fingerprint: "duplicate:#{b.number}")
        end
      end
    end

    def unpaid
      live.select { |o| o.pending_payment? && o.payment_due_at && o.payment_due_at < @now }.map do |o|
        chased = Message.exists?(order: o, kind: "payment_chaser", status: %w[draft approved sent])
        Finding.new(kind: "unpaid_past_deadline", severity: "medium", order_numbers: [ o.number ], subject: o,
                    summary: "#{o.number} (#{format('$%.2f', o.total_cents / 100.0)}) was due #{o.payment_due_at.strftime('%a %-d %b')} and is still unpaid#{' (already chased)' if chased}.",
                    action: chased ? "expire_order" : "draft_payment_chaser", fingerprint: "unpaid:#{o.number}#{':chased' if chased}")
      end
    end

    def promo_misuse
      live.select { |o| o.promo&.per_customer_limit }.group_by { |o| [ o.promo, o.customer ] }.filter_map do |(promo, customer), os|
        next unless os.size > promo.per_customer_limit
        Finding.new(kind: "promo_misuse", severity: "medium", order_numbers: os.map(&:number), subject: os.max_by(&:placed_at),
                    summary: "#{promo.code} (limit #{promo.per_customer_limit} per customer) used #{os.size} times by the same customer.",
                    action: "review", fingerprint: "promo:#{promo.code}:#{customer.id}")
      end
    end

    def unusual_quantity
      live.reject { |o| o.channel == "b2b" }.filter_map do |o|
        big = o.line_items.select { |li| li.sku.slab? && li.quantity >= UNUSUAL_LINE_QTY }
        next if big.empty?
        Finding.new(kind: "unusual_quantity", severity: "medium", order_numbers: [ o.number ], subject: o,
                    summary: "#{o.number} has #{big.map { |li| "#{li.quantity} × #{li.sku.name}" }.join(', ')}; typical lines are 1–4.",
                    action: "review", fingerprint: "qty:#{o.number}")
      end
    end

    def postcode_mismatch
      live.select { |o| o.fulfilment == "delivery" && !o.postcode.to_s.match?(/\A\d{6}\z/) }.map do |o|
        Finding.new(kind: "postcode_mismatch", severity: "medium", order_numbers: [ o.number ], subject: o,
                    summary: "#{o.number} is a delivery to postcode #{o.postcode.presence || '(blank)'}, which isn't a 6-digit Singapore postcode.",
                    action: "review", fingerprint: "postcode:#{o.number}")
      end
    end

    def basket(o) = o.line_items.map { |li| [ li.sku_id, li.quantity, li.components.map { |c| [ c.sku_id, c.quantity ] }.sort ] }.sort
  end
end
