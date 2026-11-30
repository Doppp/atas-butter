require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "renders the shell with navigation" do
    get root_path
    assert_response :success
    assert_select "nav a[aria-current=page]", text: /Dashboard/
    assert_select "#toasts"
  end
end
