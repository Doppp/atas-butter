require "test_helper"

class Orders::PlaceTest < ActiveSupport::TestCase
  NOW = Time.zone.parse("2026-12-02 10:00") # Wednesday: orders open for Friday 11 Dec

  def place(items:, slot: self.slot(date: FRIDAY + 7), channel: "shopify", **opts)
    Orders::Place.call(customer: { email: "buyer#{rand(1_000_000)}@example.com", name: "Buyer" }, slot:, items:,
                       channel:, postcode: "520111", placed_at: NOW, **opts)
  end

  test "places a priced order with a PayNow deadline and a stable number" do
    r = place(items: [ { sku: "KB-50", quantity: 3 }, { sku: "ABB", quantity: 1, components: { "KB-50" => 1, "SM-50" => 1, "YZ-50" => 1 } } ])
    assert r.ok?, r.errors.inspect
    o = r.order
    assert_equal "AT-1001", o.number
    assert_equal 3_000 + 5_000, o.subtotal_cents
    assert_equal 8_000 + 800, o.total_cents
    assert o.pending_payment?
    assert_equal Time.zone.parse("2026-12-03 23:59:59"), o.payment_due_at.change(usec: 0)
    assert_equal "AT-1002", place(items: [ { sku: "SA-50", quantity: 1 } ]).order.number
  end

  test "capacity is checked before confirming, across all channels" do
    s = slot(date: FRIDAY + 7, capacity: 10)
    assert place(items: [ { sku: "KB-50", quantity: 8 } ], slot: s).ok?
    r = place(items: [ { sku: "KB-25", quantity: 6 } ], slot: s)            # 8 + 3 slab-equivalents > 10
    refute r.ok?
    assert_match(/is full: 8 of 10 slabs booked, this order needs 3/, r.errors.first)
    assert place(items: [ { sku: "KB-25", quantity: 4 } ], slot: s).ok?     # exactly 10
    assert_equal 2, Order.count
  end

  test "weekly churn capacity" do
    Production::Settings.with(max_churns_per_week: 1) do
      r = place(items: [ { sku: "SA-50", quantity: 40 } ])                  # 2000 g > 1800 g
      refute r.ok?
      assert_match(/churn limit/, r.errors.join)
    end
  end

  test "orders after Saturday's cut-off are refused" do
    r = place(items: [ { sku: "KB-50", quantity: 1 } ], slot: slot(date: Date.new(2026, 12, 4)))
    assert_match(/closed at Sat 28 Nov 23:59/, r.errors.join)
  end

  test "manual and B2B orders can override with a recorded reason; Shopify cannot" do
    s = slot(date: FRIDAY + 7, capacity: 5)
    refute place(items: [ { sku: "KB-50", quantity: 10 } ], slot: s, override_reason: "VIP").ok?
    r = place(items: [ { sku: "KB-50", quantity: 10 } ], slot: s, channel: "b2b", override_reason: "Cafe standing order, extra churn booked")
    assert r.ok?
    assert_equal "INV-1", r.order.number
    assert_match(/Cafe standing order.*is full/, r.order.capacity_override_reason)
  end

  test "pricing errors stop the order" do
    r = place(items: [ { sku: "KB-50", quantity: 1 } ], promo_code: "NOPE")
    assert_equal [ "Unknown promo code NOPE" ], r.errors
    assert_equal 0, Order.count
  end
end
