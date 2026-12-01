module Orders
  # Places an order through the same rules for every channel:
  #   price (Pricing::Quote) → cut-off → capacity (Production::Capacity) → save.
  # All of it runs in one transaction. Rails' SQLite adapter opens IMMEDIATE
  # transactions, so two concurrent placements cannot both pass the capacity check.
  # Manual and B2B orders may exceed capacity or the cut-off only with a recorded reason.
  class Place
    PREFIX = { "shopify" => "AT-", "form" => "ATB-", "manual" => "ATB-M", "b2b" => "INV-", "gift_box" => "AT-GB" }.freeze
    START = { "shopify" => 1001, "form" => 271, "manual" => 1, "b2b" => 1, "gift_box" => 1 }.freeze
    OVERRIDABLE = %w[manual b2b].freeze

    Result = Data.define(:order, :quote, :capacity, :errors) do
      def ok? = errors.empty?
    end

    def self.call(**) = new(**).call

    def initialize(customer:, slot:, items:, channel: "manual", postcode: nil, promo_code: nil, status: "pending_payment",
                   placed_at: Time.current, override_reason: nil, external_ref: nil, number: nil, import_batch: nil)
      @customer_attrs = customer
      @slot = slot
      @items = items
      @channel = channel
      @postcode = postcode
      @promo_code = promo_code
      @status = status
      @placed_at = placed_at
      @override_reason = override_reason.presence
      @external_ref = external_ref
      @number = number
      @import_batch = import_batch
    end

    def call
      ApplicationRecord.transaction do
        email = @customer_attrs[:email].to_s.strip.downcase
        quote = Pricing::Quote.call(items: @items, postcode: @postcode, fulfilment: @slot.kind, promo_code: @promo_code,
                                    email:, on: @placed_at.to_date)
        return failure(quote:, errors: quote.errors) unless quote.ok?
        return failure(quote:, errors: [ "Customer email is required" ]) if email.empty?

        slabs = slabs_for(quote.lines)
        capacity = Production::Capacity.check(slot: @slot, slabs:, now: @placed_at)
        errors = capacity.errors.dup
        calendar = Production::Calendar.new(@slot.delivery_friday)
        unless calendar.accepting_orders?(@placed_at)
          errors << "Orders for #{@slot.delivery_friday.strftime('%-d %b')} closed at #{calendar.order_cutoff_at.strftime('%a %-d %b %H:%M')}"
        end
        if errors.any?
          return failure(quote:, capacity:, errors:) unless @override_reason && OVERRIDABLE.include?(@channel)
        end

        order = build_order(email, quote, errors)
        order.save!
        Result.new(order:, quote:, capacity:, errors: [])
      end
    rescue ActiveRecord::RecordInvalid => e
      failure(errors: e.record.errors.full_messages)
    end

    private

    def failure(quote: nil, capacity: nil, errors:) = Result.new(order: nil, quote:, capacity:, errors:)

    def slabs_for(lines)
      lines.each_with_object(Hash.new(0)) do |l, acc|
        per_unit = l.sku.box? ? l.components.to_h { |code, q| [ Sku.find_by!(code:), q.to_i ] } : l.sku.fixed_slabs
        per_unit.each { |sku, q| acc[sku] += q * l.quantity }
      end
    end

    def build_order(email, quote, errors)
      customer = Customer.find_or_create_by!(email:) do |c|
        c.name = @customer_attrs[:name].presence || email.split("@").first
        c.phone = @customer_attrs[:phone]
        c.business = @channel == "b2b"
      end
      order = Order.new(
        number: @number || next_number, channel: @channel, status: @status, customer:, delivery_slot: @slot,
        fulfilment: @slot.kind, postcode: @postcode, promo: quote.promo, promo_code: quote.promo&.code,
        subtotal_cents: quote.subtotal_cents, discount_cents: quote.discount_cents,
        delivery_fee_cents: quote.delivery_fee_cents, total_cents: quote.total_cents,
        placed_at: @placed_at, payment_due_at: (@placed_at + 1.day).end_of_day,
        paid_at: (@placed_at if @status == "paid"), external_ref: @external_ref, import_batch: @import_batch,
        capacity_override_reason: (errors.any? ? "#{@override_reason} (#{errors.join('; ')})" : nil)
      )
      quote.lines.each do |l|
        li = order.line_items.build(sku: l.sku, quantity: l.quantity, unit_price_cents: l.unit_price_cents)
        l.components.each { |code, q| li.components.build(sku: Sku.find_by!(code:), quantity: q.to_i) } if l.sku.box?
      end
      order
    end

    # Numbers are assigned once and never recomputed (the original derived IDs
    # from row counts plus hardcoded offsets, so inserting a row renumbered orders).
    def next_number
      prefix = PREFIX.fetch(@channel)
      last = Order.where(channel: @channel).where("number LIKE ?", "#{prefix}%").pluck(:number)
                  .filter_map { |n| n.delete_prefix(prefix)[/\A\d+\z/]&.to_i }.max
      "#{prefix}#{last ? last + 1 : START.fetch(@channel)}"
    end
  end
end
