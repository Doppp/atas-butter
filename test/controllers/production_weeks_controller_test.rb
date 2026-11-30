require "test_helper"

class ProductionWeeksControllerTest < ActionDispatch::IntegrationTest
  setup { travel_to Time.zone.parse("2026-11-30 09:00") }

  test "index opens this week's run" do
    get production_weeks_path
    assert_redirected_to production_week_path("2026-12-04")
    travel_to Time.zone.parse("2026-12-05 10:00") # Saturday after delivery
    get production_weeks_path
    assert_redirected_to production_week_path("2026-12-11")
  end

  test "non-Friday dates redirect to their run" do
    get production_week_path("2026-12-12")
    assert_redirected_to production_week_path("2026-12-11")
  end

  test "shows a live draft plan with batches and purchasing" do
    create_order(items: { "KB-50" => 10, "SA-50" => 6 })
    get production_week_path(FRIDAY.iso8601)
    assert_response :success
    assert_select "h1", /Friday 11 December/
    assert_select "#flavours-title"
    assert_select "td", "Kombu"
    assert_select "td", /Kombu paste/
    assert_select "button", "Approve plan"
  end

  test "approve freezes the plan and moves stock; reopen reverses it" do
    create_order(items: { "KB-50" => 10 })
    post approve_production_week_path(FRIDAY.iso8601)
    assert_redirected_to production_week_path(FRIDAY.iso8601)
    week = ProductionWeek.find_by!(delivery_date: FRIDAY)
    assert_equal "approved", week.status
    assert_equal 1, week.butter_lots.count

    follow_redirect!
    assert_select "button", "Reopen"
    post reopen_production_week_path(FRIDAY.iso8601)
    assert week.reload.draft?
    assert_equal 0, ButterLot.count
  end
end
