require "application_system_test_case"

class DashboardTooltipsTest < ApplicationSystemTestCase
  test "each tile's info icon explains it on hover and keyboard focus, closes on Escape, and stays on screen" do
    visit root_path
    assert_selector "[role=tooltip]", count: 6, visible: :all
    assert_no_selector "#tip-orders-this-week", visible: true

    find("button[aria-label='About Orders this week']").hover
    assert_selector "#tip-orders-this-week", visible: true, text: /from every channel/
    take_screenshot(screenshot: "tooltip-hover-left") if ENV["TOOLTIP_SCREENSHOTS"]

    # The right-most tile flips its bubble so it doesn't run off the screen.
    find("button[aria-label='About Approved by people']").hover
    assert_selector "#tip-approved-by-people.tip-right", visible: true
    right = page.evaluate_script("document.getElementById('tip-approved-by-people').getBoundingClientRect().right")
    assert_operator right, :<=, page.evaluate_script("window.innerWidth")
    take_screenshot(screenshot: "tooltip-hover-right") if ENV["TOOLTIP_SCREENSHOTS"]

    # Keyboard: focus shows it, Escape dismisses it.
    find("h1").hover
    page.execute_script("document.querySelector(\"button[aria-label='About Agent first try']\").focus()")
    assert_selector "#tip-agent-first-try", visible: true, text: /first answer passes every rule/
    page.send_keys(:escape)
    assert_no_selector "#tip-agent-first-try", visible: true
  end
end
