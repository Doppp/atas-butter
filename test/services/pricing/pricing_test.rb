require "test_helper"

# Cases replay the original sheet formulas (docs/original-system.md §3), plus the fixes.
class PricingTest < ActiveSupport::TestCase
  def fee(postcode, subtotal, fulfilment = "delivery") =
    Pricing::DeliveryFee.call(postcode:, subtotal_cents: subtotal, fulfilment:).fee_cents

  test "delivery fee tiers from the Postcode tab" do
    assert_equal 1200, fee("018956", 3800)   # 2-digit prefix 01
    assert_equal 1200, fee("238823", 3800)   # 23
    assert_equal 1800, fee("819663", 3800)   # 3-digit 819
    assert_equal 1800, fee("637331", 3800)
    assert_equal 2400, fee("098585", 3800)   # Sentosa 098
    assert_equal 800, fee("520111", 3800)    # default
    assert_equal 800, fee("", 3800)
  end

  test "free delivery strictly over $119, and for pickup" do
    assert_equal 0, fee("098585", 12_000)
    assert_equal 2400, fee("098585", 11_900) # the original used > 119, not >=
    assert_equal 0, fee("098585", 3800, "pickup")
  end

  test "2023 bundle prices: 3/6/9/12 slabs = $38/$68/$98/$120, buttermilk $10/L" do
    assert_equal 4_800, Pricing::Bundle.price_cents(slabs: 3, buttermilk_l: 1)
    assert_equal 6_800, Pricing::Bundle.price_cents(slabs: 6)
    assert_equal 9_800, Pricing::Bundle.price_cents(slabs: 9)
    assert_equal 12_000, Pricing::Bundle.price_cents(slabs: 12)
    assert_raises(Pricing::Bundle::InvalidSize) { Pricing::Bundle.price_cents(slabs: 5) } # the sheet returned $0
  end

  test "percent promo replays the sheet's 0.9 multiplier; fixed replays -5" do
    mw = Promo.create!(code: "MW", discount_type: "percent", percent_off: 10)
    five = Promo.create!(code: "FIVE", discount_type: "fixed", amount_off_cents: 500)
    assert_equal 680, Pricing::PromoCheck.call(code: "mw", email: "a@example.com", subtotal_cents: 6_800).discount_cents # 68 × 0.9 = 61.20
    assert_equal 500, Pricing::PromoCheck.call(code: "FIVE", email: "a@example.com", subtotal_cents: 3_800).discount_cents # 38 − 5 = 33
    assert mw.persisted? && five.persisted?
  end

  test "promo type is explicit: no sign convention, no mixed values" do
    refute Promo.new(code: "X1", discount_type: "fixed", amount_off_cents: -500).valid?
    refute Promo.new(code: "X3", discount_type: "percent", percent_off: 110).valid?
    refute Promo.new(code: "X4", discount_type: "percent", percent_off: 10, amount_off_cents: 500).valid?
    refute Promo.new(code: "X5", discount_type: "bogus").valid?
  end

  test "fixed discounts never exceed the subtotal" do
    Promo.create!(code: "BIG", discount_type: "fixed", amount_off_cents: 10_000)
    assert_equal 3_800, Pricing::PromoCheck.call(code: "BIG", email: "a@example.com", subtotal_cents: 3_800).discount_cents
  end

  test "whitelist, dates and unknown codes" do
    sorry = Promo.find_by!(code: "SORRY20")
    sorry.eligibilities.create!(email: "Upset@Example.com")
    assert Pricing::PromoCheck.call(code: "SORRY20", email: "upset@example.com", subtotal_cents: 1000).ok?
    refute Pricing::PromoCheck.call(code: "SORRY20", email: "other@example.com", subtotal_cents: 1000).ok?
    refute Pricing::PromoCheck.call(code: "BOUSS23", email: "a@example.com", subtotal_cents: 1000).ok?
    Promo.create!(code: "OLD", discount_type: "percent", percent_off: 5, ends_on: Date.new(2026, 1, 1))
    assert_match(/expired/, Pricing::PromoCheck.call(code: "OLD", email: "a@example.com", subtotal_cents: 1000, on: Date.new(2026, 6, 1)).error)
  end

  test "per-customer caps count every channel and ignore cancelled orders" do
    promo = Promo.find_by!(code: "WELCOME10")
    order = create_order(items: { "KB-50" => 3 })
    order.update!(promo:, channel: "manual")
    check = -> { Pricing::PromoCheck.call(code: "WELCOME10", email: order.customer.email, subtotal_cents: 3000) }
    assert_match(/already been used/, check.call.error)
    order.update!(status: "cancelled")
    assert check.call.ok?
  end

  test "global redemption cap" do
    promo = Promo.create!(code: "FIRST2", discount_type: "percent", percent_off: 10, max_redemptions: 2)
    2.times { create_order(items: { "KB-50" => 1 }).update!(promo:) }
    assert_match(/usage limit/, Pricing::PromoCheck.call(code: "FIRST2", email: "new@example.com", subtotal_cents: 1000).error)
  end

  test "quote: total = subtotal − item discount + delivery; threshold uses the pre-discount subtotal" do
    q = Pricing::Quote.call(items: [ { sku: "KB-50", quantity: 12 } ], postcode: "098585", promo_code: "WELCOME10", email: "new@example.com")
    assert q.ok?
    assert_equal 12_000, q.subtotal_cents
    assert_equal 1_200, q.discount_cents
    assert_equal 0, q.delivery_fee_cents         # $120 > $119 before discount
    assert_equal 10_800, q.total_cents

    q = Pricing::Quote.call(items: [ { sku: "KB-50", quantity: 3 } ], postcode: "018956")
    assert_equal 3_000 + 1_200, q.total_cents     # the fee is charged (the original never added it)
  end

  test "quote validates boxes and quantities" do
    q = Pricing::Quote.call(items: [ { sku: "ABB", quantity: 1, components: { "KB-50" => 2 } } ], postcode: "520111")
    assert_includes q.errors, "Atas Butter Box: choose exactly 3 slabs (got 2)"
    q = Pricing::Quote.call(items: [ { sku: "KB-50", quantity: 0 } ], postcode: "520111")
    refute q.ok?
  end
end
