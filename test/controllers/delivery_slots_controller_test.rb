require "test_helper"

class DeliverySlotsControllerTest < ActionDispatch::IntegrationTest
  setup { travel_to Time.zone.parse("2026-12-01 10:00") }

  test "lists slots with usage, and edits capacity in place" do
    s = slot
    create_order(items: { "KB-50" => 4, "KB-25" => 2 })
    get delivery_slots_path
    assert_response :success
    assert_select "##{ActionView::RecordIdentifier.dom_id(s)}", /5 \/ 250/

    patch delivery_slot_path(s), params: { delivery_slot: { capacity_slabs: 40 } }, as: :turbo_stream
    assert_equal 40, s.reload.capacity_slabs
    assert_match(/turbo-stream action="replace"/, response.body)
    assert_match(/5 \/ 40/, response.body)
  end

  test "adds a slot" do
    post delivery_slots_path, params: { delivery_slot: { date: "2026-12-18", kind: "pickup", window: "13:00-18:00", capacity_slabs: 80 } }
    assert_redirected_to delivery_slots_path
    assert DeliverySlot.exists?(date: Date.new(2026, 12, 18), kind: "pickup")
  end
end
