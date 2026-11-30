require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "renders the shell with navigation and the simulated-agent label" do
    get root_path
    assert_response :success
    assert_select "nav a[aria-current=page]", text: /Dashboard/
    assert_select "aside", text: /Simulated agent/
    assert_select "#toasts"
  end
end
