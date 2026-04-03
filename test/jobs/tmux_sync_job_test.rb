require "test_helper"

class TmuxSyncJobTest < ActiveSupport::TestCase
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo", tmux_socket_path: "/tmp/tmux-test")
    @job = TmuxSyncJob.new
  end

  test "matches tmux sessions to work items by worktree path" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature-worktree"
    )

    @job.define_singleton_method(:`) do |cmd|
      "my-session:/work/feature-worktree\nother:/work/other\n"
    end

    @job.perform(@project)

    assert_equal "my-session", @job.tmux_sessions[item.id]
  end

  test "skips when no tmux socket configured" do
    @project.update!(tmux_socket_path: nil)

    @job.perform(@project)

    assert_equal({}, @job.tmux_sessions)
  end

  test "handles no matching sessions" do
    create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature-worktree"
    )

    @job.define_singleton_method(:`) do |cmd|
      "unrelated:/work/unrelated\n"
    end

    @job.perform(@project)

    assert_empty @job.tmux_sessions
  end

  test "handles tmux command failure" do
    @job.define_singleton_method(:`) do |cmd|
      ""
    end

    assert_nothing_raised { @job.perform(@project) }
    assert_equal({}, @job.tmux_sessions)
  end
end
