require "application_system_test_case"

class SidebarTest < ApplicationSystemTestCase
  test "collapses to an icon rail, remembers it across pages, and expands again" do
    visit root_path
    sidebar = find("#sidebar")
    assert_equal "false", sidebar["data-collapsed"]
    width = -> { page.evaluate_script("document.getElementById('sidebar').getBoundingClientRect().width").round }
    assert_operator width.call, :>, 200

    assert_no_selector "#sidebar button", text: /Collapse/  # icon only, no visible word
    click_button "Collapse sidebar"                          # matched by its accessible name
    assert_equal "true", find("#sidebar")["data-collapsed"]
    sleep 0.3 # width transition
    assert_operator width.call, :<, 80
    assert_selector "#sidebar a[title='Orders']"          # hover label on each icon
    assert_selector "#sidebar a", text: "Orders", visible: :all # name kept for screen readers

    click_link "Orders"                                    # the choice persists to the next page
    assert_equal "true", find("#sidebar")["data-collapsed"]
    assert_equal "false", find("#sidebar button[aria-controls=sidebar]")["aria-expanded"]

    assert_selector "#sidebar button[aria-label='Expand sidebar']"
    page.send_keys("\\")                                   # keyboard shortcut toggles it back
    assert_equal "false", find("#sidebar")["data-collapsed"]
    visit root_path
    assert_equal "false", find("#sidebar")["data-collapsed"]
  end
end
