require "test_helper"

class SyncAllJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")
    @job = SyncAllJob.new

    # Save originals and stub sub-jobs to no-op
    @original_branch_perform = BranchSyncJob.instance_method(:perform)
    @original_github_perform = GithubSyncJob.instance_method(:perform)
    @original_tmux_perform = TmuxSyncJob.instance_method(:perform)
    @original_tmux_sessions = TmuxSyncJob.instance_method(:tmux_sessions)
    BranchSyncJob.define_method(:perform) { |_project| }
    GithubSyncJob.define_method(:perform) { |_project| }
    TmuxSyncJob.define_method(:perform) { |_project| }
    TmuxSyncJob.define_method(:tmux_sessions) { {} }
  end

  teardown do
    # Restore original methods
    BranchSyncJob.define_method(:perform, @original_branch_perform)
    GithubSyncJob.define_method(:perform, @original_github_perform)
    TmuxSyncJob.define_method(:perform, @original_tmux_perform)
    TmuxSyncJob.define_method(:tmux_sessions, @original_tmux_sessions)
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

  test "schedules WorkItemSyncJob for ranked active items" do
    ranked = @project.work_items.create!(
      branch_name: "ranked-item",
      title: "Ranked",
      gh_pr_number: 1,
      gh_pr_state: "open",
      priority_position: 2
    )
    @project.work_items.create!(
      branch_name: "unranked-item",
      title: "Unranked",
      gh_pr_number: 2,
      gh_pr_state: "open",
      priority_position: nil
    )
    @project.work_items.create!(
      branch_name: "archived-ranked",
      title: "Archived",
      gh_pr_number: 3,
      gh_pr_state: "open",
      priority_position: 1,
      archived: true
    )

    @job.perform(@project)

    assert_enqueued_with(job: WorkItemSyncJob, args: [ranked.id])

    enqueued_item_ids = enqueued_jobs.select { |j| j["job_class"] == "WorkItemSyncJob" }
      .map { |j| j["arguments"].first }
    assert_equal [ranked.id], enqueued_item_ids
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
