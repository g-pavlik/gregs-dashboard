require "test_helper"

class SoftDeprioritizeJobTest < ActiveSupport::TestCase
  include TestAccountHelper

  setup do
    @project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo")
    @item = @project.work_items.create!(title: "Winding Down", priority_position: 1)
  end

  test "deprioritizes item whose tmux session is gone" do
    @item.branches.create!(project: @project, branch_name: "done-feat", tmux_session: nil)

    SoftDeprioritizeJob.perform_now(@item.id)

    assert_nil @item.reload.priority_position
  end

  test "does nothing while a tmux session is still active" do
    @item.branches.create!(project: @project, branch_name: "still-going", tmux_session: "live-sess")

    SoftDeprioritizeJob.perform_now(@item.id)

    assert_equal 1, @item.reload.priority_position
  end

  test "ignores deleted or already-unranked items" do
    @item.update!(priority_position: nil)
    SoftDeprioritizeJob.perform_now(@item.id)
    assert_nil @item.reload.priority_position

    assert_nothing_raised { SoftDeprioritizeJob.perform_now(-1) }
  end
end
