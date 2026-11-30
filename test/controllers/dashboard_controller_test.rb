require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "renders the shell with navigation" do
    get root_path
    assert_response :success
    assert_select "nav a[aria-current=page]", text: /Dashboard/
    assert_select "#toasts"
  end

  test "shows this week's numbers, charts with table views, and what needs attention" do
    travel_to Time.zone.parse("2026-12-07 09:00") # Monday of the 11 Dec run
    create_order(items: { "KB-50" => 4, "SM-50" => 2 })
    create_order(items: { "KB-50" => 300 }, slot: slot(kind: "pickup", window: "13:00-18:00", capacity: 120))
    get root_path
    assert_select ".stat-value", "2"
    assert_select ".stat-label", "Agent first try"
    assert_select ".stat-label", "Approved by people"
    assert_select ".stat-label", text: "Agent success", count: 0
    assert_select "button[aria-label='About Agent first try'][aria-describedby='tip-agent-first-try']"
    assert_select "[role=tooltip]#tip-agent-first-try", /first answer passes every rule/
    assert_select "[role=tooltip]", 6
    assert_select "#revenue-title"
    assert_select "details summary", "Table view"
    assert_select "li[aria-label^='Kombu: 304']"
    assert_select "#attention-title"
    assert_match(/booked against a capacity of 120/, response.body)
  end
end
