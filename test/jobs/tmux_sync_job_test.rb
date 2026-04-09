require "test_helper"

class TmuxSyncJobTest < ActiveSupport::TestCase
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo", tmux_socket_path: "/tmp/tmux-test")
    @job = TmuxSyncJob.new
  end

  test "writes tmux session to branch record" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature-worktree"
    )

    @job.define_singleton_method(:`) do |cmd|
      "my-session:/work/feature-worktree\nother:/work/other\n"
    end

    @job.perform(@project)

    assert_equal "my-session", item.branches.first.reload.tmux_session
  end

  test "clears tmux session when session no longer active" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/feature-worktree",
      tmux_session: "old-session"
    )

    @job.define_singleton_method(:`) do |cmd|
      "other:/work/other\n"
    end

    @job.perform(@project)

    assert_nil item.branches.first.reload.tmux_session
  end

  test "skips when no tmux socket configured" do
    @project.update!(tmux_socket_path: nil)

    item = create_work_item_with_branch(
      project: @project, branch_name: "feature",
      title: "Feature", worktree_path: "/work/wt", tmux_session: "stale"
    )

    @job.perform(@project)

    # No change — job returns early
    assert_equal "stale", item.branches.first.reload.tmux_session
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

    assert_nil find_branch(@project, "feature").tmux_session
  end

  test "clears tmux session on branches without worktree" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "no-wt",
      title: "No WT", worktree_path: nil, tmux_session: "stale"
    )

    @job.define_singleton_method(:`) do |cmd|
      ""
    end

    @job.perform(@project)

    assert_nil item.branches.first.reload.tmux_session
  end
end
