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
end
