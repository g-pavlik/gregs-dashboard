require "application_system_test_case"

class DashboardTest < ApplicationSystemTestCase
  test "visit root and see heading" do
    visit root_url
    assert_text "Dev Dashboard"
  end

  test "see cog icon" do
    visit root_url
    assert_selector "button[aria-label='Settings']"
  end

  test "drawer is hidden on initial load" do
    visit root_url
    assert_no_selector "h2", text: "Settings"
  end
end
