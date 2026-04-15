require "test_helper"

class HookEventsControllerTest < ActionDispatch::IntegrationTest
  include TestAccountHelper

  setup do
    login_as
    @account = current_account
    create_project(name: "Test", path: "/work/gregs-project-dashboard")
  end

  test "index renders hook events page" do
    get hook_events_path
    assert_response :success
    assert_select "h2", "Hook Events"
  end

  test "index shows recent events" do
    HookEvent.create!(
      account: @account,
      hook_type: "tmux",
      status: "ok",
      actions: '["Created WI#1 for branch test"]'
    )

    get hook_events_path
    assert_select "[data-testid='hook-event-row']", 1
    assert_select "td", /tmux/
    assert_select "li", /Created WI#1/
  end

  test "index shows empty state" do
    get hook_events_path
    assert_select "p", /No hook events yet/
  end
end
