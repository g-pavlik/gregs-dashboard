require "test_helper"

class SyncAllJobTest < ActiveSupport::TestCase
  setup do
    @project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")
    @job = SyncAllJob.new

    # Stub all sub-jobs to no-op
    BranchSyncJob.define_method(:perform) { |_project| }
    GithubSyncJob.define_method(:perform) { |_project| }
    TmuxSyncJob.define_method(:perform) { |_project| }
    TmuxSyncJob.define_method(:tmux_sessions) { {} }
  end

  teardown do
    # Restore original methods
    BranchSyncJob.remove_method(:perform) if BranchSyncJob.method_defined?(:perform, false)
    GithubSyncJob.remove_method(:perform) if GithubSyncJob.method_defined?(:perform, false)
    TmuxSyncJob.remove_method(:perform) if TmuxSyncJob.method_defined?(:perform, false)
    TmuxSyncJob.remove_method(:tmux_sessions) if TmuxSyncJob.method_defined?(:tmux_sessions, false)
  end

  test "link_stacks sets parent when gh_pr_base_branch matches another item's branch" do
    main_branch = @project.main_branch
    parent_item = @project.work_items.create!(
      branch_name: "feature-main",
      title: "Main Feature",
      gh_pr_base_branch: main_branch,
      gh_pr_state: "open"
    )
    child_item = @project.work_items.create!(
      branch_name: "feature-sub",
      title: "Sub Feature",
      gh_pr_base_branch: "feature-main",
      gh_pr_state: "open"
    )

    @job.perform(@project)

    child_item.reload
    assert_equal parent_item, child_item.parent
    assert_nil parent_item.reload.parent
  end

  test "link_stacks clears ancestry when base branch becomes main" do
    main_branch = @project.main_branch
    parent_item = @project.work_items.create!(
      branch_name: "feature-main",
      title: "Main Feature",
      gh_pr_base_branch: main_branch,
      gh_pr_state: "open"
    )
    child_item = @project.work_items.create!(
      branch_name: "feature-sub",
      title: "Sub Feature",
      gh_pr_base_branch: "feature-main",
      gh_pr_state: "open",
      parent: parent_item
    )

    # Now update the child to target main instead
    child_item.update!(gh_pr_base_branch: main_branch)

    @job.perform(@project)

    child_item.reload
    assert_nil child_item.parent
  end

  test "link_stacks ignores items with no matching parent branch" do
    @project.work_items.create!(
      branch_name: "feature-orphan",
      title: "Orphan",
      gh_pr_base_branch: "nonexistent-branch",
      gh_pr_state: "open"
    )

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "feature-orphan")
    assert_nil item.parent
  end
end
