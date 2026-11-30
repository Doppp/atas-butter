module Evals
  # Builds a small, known world for one eval case. Everything is created inside
  # the suite's rolled-back transaction.
  class World
    FRIDAY = Date.new(2026, 12, 11)
    NOW = Time.zone.parse("2026-12-03 09:00")

    def initialize
      @seq = 0
    end

    def slot(date: FRIDAY, kind: "delivery", window: kind == "pickup" ? "13:00-18:00" : "14:00-19:00", capacity: 250)
      DeliverySlot.find_or_create_by!(date:, kind:, window:) { |s| s.capacity_slabs = capacity }
    end

    def order(items:, status: "paid", slot: self.slot, placed_at: NOW - 2.days, postcode: "520111", customer: nil, promo: nil, channel: "shopify")
      @seq += 1
      customer ||= Customer.create!(name: "Eval Customer#{@seq}", email: "eval#{@seq}@example.com")
      o = Order.new(number: "EV-#{1000 + @seq}", channel:, status:, customer:, delivery_slot: slot, postcode:, promo:,
                    promo_code: promo&.code, placed_at:, payment_due_at: (placed_at + 1.day).end_of_day,
                    fulfilment: slot.kind)
      items.each { |code, q| o.line_items.build(sku: Sku.find_by!(code:), quantity: q, unit_price_cents: Sku.find_by!(code:).price_cents) }
      subtotal = o.line_items.sum { |li| li.unit_price_cents * li.quantity }
      fee = Pricing::DeliveryFee.call(postcode:, subtotal_cents: subtotal, fulfilment: slot.kind).fee_cents
      o.assign_attributes(subtotal_cents: subtotal, delivery_fee_cents: fee, total_cents: subtotal + fee)
      o.save!
      o
    end

    def week(friday = FRIDAY) = ProductionWeek.for(friday).tap { |w| w.save! if w.new_record? }

    # Rising Kombu demand over four weeks, then a normal mix this week.
    def trending_kombu
      [ 28, 21, 14, 7 ].each_with_index { |d, i| order(items: { "KB-50" => 40 + i * 10 }, slot: slot(date: FRIDAY - d)) }
      order(items: { "KB-50" => 80, "SA-50" => 12, "YZ-25" => 4 })
    end

    def flat_mix
      [ 28, 21, 14, 7 ].each { |d| order(items: { "SM-50" => 20 }, slot: slot(date: FRIDAY - d)) }
      order(items: { "SM-50" => 18, "ML-50" => 6 })
    end

    # One of each problem the anomaly scan should find, plus clean orders.
    def planted_problems
      base = NOW - 2.days
      slot(kind: "pickup", capacity: 120)   # create first, so later lookups keep this capacity
      dup_customer = Customer.create!(name: "Repeat Buyer", email: "repeat@example.com")
      order(items: { "KB-50" => 2 }, customer: dup_customer, placed_at: base)
      order(items: { "KB-50" => 2 }, customer: dup_customer, placed_at: base + 3.minutes)
      order(items: { "TP" => 1 }, status: "pending_payment", placed_at: NOW - 3.days, slot: slot(kind: "pickup"))
      order(items: { "KB-50" => 36 })
      order(items: { "PP" => 1 }, postcode: "52011")
      promo = Promo.find_by!(code: "WELCOME10")
      twice = Customer.create!(name: "Promo Twice", email: "twice@example.com")
      2.times { |i| order(items: { "GU-50" => 2 }, customer: twice, promo:, placed_at: base + i.hours, slot: slot(kind: "pickup")) }
      order(items: { "SA-50" => 70, "KB-50" => 50 }, channel: "b2b", slot: slot(kind: "pickup", capacity: 120)) # 127.5 > 120
      3.times { order(items: { "SM-50" => 2, "YZ-25" => 1 }) }
    end

    def clean_week = 4.times { order(items: { "SM-50" => 2, "KB-50" => 1 }) }
  end
end
