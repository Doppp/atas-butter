require "application_system_test_case"

class SidebarTest < ApplicationSystemTestCase
  test "collapses to an icon rail, remembers it across pages, and expands again" do
    visit root_path
    assert_selector "#sidebar[data-collapsed=false]"
    width = -> { page.evaluate_script("document.getElementById('sidebar').getBoundingClientRect().width").round }
    assert_operator width.call, :>, 200

    assert_no_selector "#sidebar button", text: /Collapse/  # icon only, no visible word
    click_button "Collapse sidebar"                          # matched by its accessible name
    assert_selector "#sidebar[data-collapsed=true]"
    assert(Timeout.timeout(3) { sleep 0.05 until width.call < 80; true }) # after the width transition
    assert_selector "#sidebar a[title='Orders']"          # hover label on each icon
    assert_selector "#sidebar a", text: "Orders", visible: :all # name kept for screen readers

    click_link "Orders"                                    # the choice persists to the next page
    assert_selector "h1", text: "Orders"
    assert_selector "#sidebar[data-collapsed=true] button[aria-controls=sidebar][aria-expanded=false][aria-label='Expand sidebar']"

    page.send_keys("\\")                                   # keyboard shortcut toggles it back
    assert_selector "#sidebar[data-collapsed=false]"
    visit root_path
    assert_selector "#sidebar[data-collapsed=false]"
  end
end
