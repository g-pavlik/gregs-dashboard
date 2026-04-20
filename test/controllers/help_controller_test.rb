require "test_helper"

class HelpControllerTest < ActionDispatch::IntegrationTest
  include TestAccountHelper

  setup do
    login_as
  end

  test "show renders help page without error" do
    get help_path
    assert_response :success
    assert_select "h2", "Help & Assumptions"
  end

  test "show renders all collapsible sections" do
    get help_path
    assert_select "details", minimum: 5
    assert_select "summary", text: /How work items are created/
    assert_select "summary", text: /How stacks work/
    assert_select "summary", text: /How forges connect/
  end
end
