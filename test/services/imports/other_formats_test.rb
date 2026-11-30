require "test_helper"

class Imports::OtherFormatsTest < ActiveSupport::TestCase
  setup { travel_to Time.zone.parse("2026-12-01 14:00") }

  test "Google Form responses become bundle-priced orders, with delivery now charged" do
    batch = Imports::GoogleFormCsv.call(file_fixture("google_form_responses.csv").read)
    assert_equal 2, batch.created_count
    assert_equal 2, batch.row_errors.size
    assert_match(/no bundle for 5 slabs/, batch.row_errors.first["error"])   # the sheet priced this at $0
    assert_match(/can't read delivery date/, batch.row_errors.last["error"])

    one = Order.joins(:customer).find_by!(customers: { email: "form.one@example.com" })
    assert_equal "form", one.channel
    assert_equal "14:00-19:00", one.delivery_slot.window
    assert_equal 4_800, one.subtotal_cents                 # 3 slabs $38 + 1 L buttermilk $10
    assert_equal 2_400, one.delivery_fee_cents             # Sentosa 098
    assert_equal 7_200, one.total_cents
    assert_equal({ "KB-50" => 2, "SM-50" => 1, "BM" => 1 }, one.line_items.to_h { |li| [ li.sku.code, li.quantity ] })

    two = Order.joins(:customer).find_by!(customers: { email: "form.two@example.com" })
    assert_equal 6_800, two.subtotal_cents
    assert_equal 680, two.discount_cents                   # the sheet's 0.9 multiplier, as an explicit 10%
    assert_equal 6_800 - 680 + 800, two.total_cents

    assert_equal 0, Imports::GoogleFormCsv.call(file_fixture("google_form_responses.csv").read).created_count
  end

  test "form responses are refused when the slot is full" do
    DeliverySlot.create!(date: FRIDAY, kind: "delivery", window: "14:00-19:00", capacity_slabs: 4)
    batch = Imports::GoogleFormCsv.call(file_fixture("google_form_responses.csv").read)
    assert_equal 1, batch.created_count
    assert batch.row_errors.any? { |e| e["error"].include?("is full") }
  end

  test "Shopify order JSON (webhook shape)" do
    json = {
      orders: [ {
        name: "#7001", created_at: "2026-12-01T09:00:00+08:00", financial_status: "paid", email: "json.buyer@example.com",
        customer: { first_name: "Json", last_name: "Buyer" }, shipping_address: { zip: "238823" },
        line_items: [ { title: "Kombu Butter - 50g", quantity: 2 }, { title: "Atas Butter Box - Kombu / Mala / Mala", quantity: 1 } ],
        shipping_lines: [ { price: "12.00" } ], subtotal_price: "70.00", total_discounts: "0.00", total_price: "82.00",
        note_attributes: [ { name: "Delivery Date", value: "2026-12-11,14:00-19:00,localDelivery,Atas Butter" } ]
      } ]
    }.to_json
    batch = Imports::ShopifyJson.call(json)
    assert_equal 1, batch.created_count, batch.row_errors.inspect
    o = Order.find_by!(number: "AT-7001")
    assert_equal 8_200, o.total_cents
    assert_equal({ "KB-50" => 1, "ML-50" => 2 }, o.line_items.find { |li| li.sku.box? }.slab_requirements.transform_keys(&:code))
  end

  test "sample files import cleanly through the real importers" do
    assert Imports::ShopifyCsv.call(Demo::Samples.shopify_csv).created_count.positive?
    form = Imports::GoogleFormCsv.call(Demo::Samples.google_form_csv)
    assert form.created_count.positive?, form.row_errors.inspect
  end
end
