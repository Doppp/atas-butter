require "application_system_test_case"

# The keyboard-driven review queue end to end, in a real browser: Stimulus key
# handling, Turbo Stream card replacement, the live nav count and toasts.
class ApprovalsTest < ApplicationSystemTestCase
  setup do
    travel_to Time.zone.parse("2026-12-03 09:00")
    create_order(items: { "KB-50" => 30 })                       # unusual quantity
    create_order(items: { "SA-50" => 1 }).update!(postcode: "1234") # bad postcode
    week = ProductionWeek.for(FRIDAY).tap(&:save!)
    Agent::Runner.new(provider: Agent::MockProvider.new(script: [ nil ])).run(:anomaly_scan, week)
  end

  test "approve with a, reject with r and a reason, without leaving the page" do
    visit approvals_path
    assert_selector "article[data-pending=true]", count: 2
    within("nav") { assert_selector "#nav_count_approvals", text: "2" }

    # page.send_keys types into whatever has focus, like a real keyboard.
    # (find("body").send_keys would refocus <body> and drop the card focus.)
    page.send_keys("j")
    page.send_keys("a")
    assert_text "Approved:"                                     # toast
    assert_selector "article[data-pending=false]", count: 1
    within("nav") { assert_selector "#nav_count_approvals", text: "1" }

    page.send_keys("j")
    page.send_keys("r")
    fill_in "reason", with: "Known caterer, confirmed by phone"
    find_field("reason").send_keys(:enter)
    assert_text "Rejected and logged:"
    assert_text "Known caterer, confirmed by phone"
    assert_no_selector "article[data-pending=true]"
    assert_equal 0, Proposal.pending.count
  end
end
