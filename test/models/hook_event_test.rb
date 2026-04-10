require "test_helper"

class HookEventTest < ActiveSupport::TestCase
  setup do
    @account = Account.current
  end

  test "action_list parses JSON actions" do
    event = HookEvent.create!(
      account: @account,
      hook_type: "tmux",
      status: "ok",
      actions: '["Created WI#1","Set tmux session"]'
    )
    assert_equal ["Created WI#1", "Set tmux session"], event.action_list
  end

  test "action_list returns empty array for nil" do
    event = HookEvent.new(actions: nil)
    assert_equal [], event.action_list
  end

  test "recent scope returns last 20 ordered by newest first" do
    25.times { |i| HookEvent.create!(account: @account, hook_type: "tmux", status: "ok", actions: "[]") }

    assert_equal 20, HookEvent.recent.count
    assert_operator HookEvent.recent.first.created_at, :>=, HookEvent.recent.last.created_at
  end
end
