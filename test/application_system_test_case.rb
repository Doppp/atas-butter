require "test_helper"

# Capybara 3.40 resets Chrome with the DevTools call
# Storage.clearDataForOrigin(origin: "*"), which current Chrome rejects with
# "* is not a valid URL", failing every system test in teardown. Instead, clear
# cookies and then storage for the test server's own origin, which is the only
# origin these tests use.
module ChromeOriginResetFix
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"
    super("Network.clearBrowserCookies")
    server = Capybara.current_session.server
    super(cmd, params.merge(origin: "http://#{server.host}:#{server.port}")) if server
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeOriginResetFix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]
end
