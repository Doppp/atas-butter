require "test_helper"

class OrdersControllerTest < ActionDispatch::IntegrationTest
  setup { travel_to Time.zone.parse("2026-12-01 10:00") }

  test "lists, filters and paginates" do
    create_order(items: { "KB-50" => 1 }, number: "AT-2001")
    create_order(items: { "KB-50" => 1 }, number: "AT-2002", status: "cancelled")
    get orders_path(status: "cancelled")
    assert_response :success
    assert_select "turbo-frame#orders td a", text: "AT-2002"
    assert_select "turbo-frame#orders td a", text: "AT-2001", count: 0
    get orders_path(q: "2001")
    assert_select "turbo-frame#orders td a", text: "AT-2001"
  end

  test "places a manual order with capacity and price checks" do
    s = slot
    post orders_path, params: { order: { channel: "manual", slot_id: s.id, name: "Walk In", email: "walkin@example.com",
                                         postcode: "520111", quantities: { "KB-50" => "3" }, box: { "KB-50" => "1", "SM-50" => "2" } } }
    order = Order.last
    assert_redirected_to order_path(order)
    assert_equal "ATB-M1", order.number
    assert_equal 3_000 + 5_000 + 800, order.total_cents
  end

  test "shows errors and keeps the form when an order is refused" do
    post orders_path, params: { order: { channel: "manual", slot_id: slot(capacity: 2).id, name: "Big", email: "big@example.com",
                                         quantities: { "KB-50" => "5" } } }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", /is full/
  end

  test "live quote returns a turbo stream" do
    post quote_orders_path, params: { order: { slot_id: slot.id, postcode: "098585", quantities: { "KB-50" => "2" } } }, as: :turbo_stream
    assert_response :success
    assert_match(/turbo-stream action="replace" target="quote"/, response.body)
    assert_match(/Sentosa/, response.body)
  end

  test "mark paid and cancel" do
    o = create_order(items: { "KB-50" => 1 }, status: "pending_payment")
    post mark_paid_order_path(o)
    assert o.reload.paid?
    post cancel_order_path(o)
    assert o.reload.cancelled?
  end

  test "customer details are masked; full details only on request, and logged" do
    o = create_order(items: { "KB-50" => 1 })
    o.customer.update!(name: "Tanya Sim", email: "tanya.sim@example.com", phone: "+65 0000 1234")
    get orders_path
    assert_no_match(/tanya\.sim@example\.com|Tanya Sim/, response.body)
    assert_match(/Tanya S\./, response.body)

    get order_path(o)
    assert_no_match(/tanya\.sim@example\.com/, response.body)
    assert_select "button", "Show contact details"

    get contact_order_path(o)
    assert_match(/tanya\.sim@example\.com/, response.body)
    assert_match(/views are logged/, response.body)
  end
end
