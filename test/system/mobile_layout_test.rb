require "application_system_test_case"

# Every page at phone width (390 × 844) with full demo data: the page itself must
# never scroll sideways. Wide content (tables) may scroll inside its own card.
# Set MOBILE_SCREENSHOTS=1 to save a screenshot of each page to tmp/screenshots.
class MobileLayoutTest < ApplicationSystemTestCase
  WIDTH, HEIGHT = 390, 844

  setup do
    Demo::Generator.call
    # Headless Chrome won't size a window below 500px, so emulate a 390px viewport.
    # mobile: false keeps the viewport fixed; with mobile: true Chrome zooms out to
    # fit too-wide content, which hides the overflow this test is looking for.
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: WIDTH, height: HEIGHT, deviceScaleFactor: 1, mobile: false)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  def pages
    order = Order.where(status: "pending_payment").first || Order.first
    run = AgentRun.order(:id).find { |r| r.attempts.size > 1 } || AgentRun.first
    current = Production::Calendar.current_delivery_date
    {
      "dashboard" => root_path, "production" => production_week_path(current.iso8601),
      "production-next" => production_week_path((current + 7).iso8601), "orders" => orders_path,
      "order" => order_path(order), "order-new" => new_order_path, "slots" => delivery_slots_path,
      "messages" => messages_path, "message" => message_path(Message.first), "anomalies" => anomalies_path,
      "approvals" => approvals_path, "agent-runs" => agent_runs_path, "agent-run" => agent_run_path(run),
      "failures" => failures_agent_runs_path, "evals" => evals_path, "imports" => imports_path
    }
  end

  test "no page scrolls sideways at phone width" do
    overflow = pages.filter_map do |name, path|
      visit path
      assert_selector "h1"
      take_screenshot(screenshot: "mobile-#{name}") if ENV["MOBILE_SCREENSHOTS"]
      assert_equal WIDTH, page.evaluate_script("window.innerWidth")
      extra = page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth")
      "#{name}: #{extra}px too wide" if extra.positive?
    end
    assert_empty overflow
  end
end
