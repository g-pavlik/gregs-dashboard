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

  test "promotes unranked item with tmux session to bottom of ranked list" do
    ranked_item = @project.work_items.create!(
      branch_name: "ranked-feature",
      title: "Ranked",
      priority_position: 3,
      worktree_path: "/work/ranked",
      gh_pr_state: "open"
    )
    unranked_item = @project.work_items.create!(
      branch_name: "unranked-feature",
      title: "Unranked with tmux",
      priority_position: nil,
      worktree_path: "/work/unranked",
      gh_pr_state: "open"
    )

    TmuxSyncJob.define_method(:tmux_sessions) { { unranked_item.id => "session-1" } }

    @job.perform(@project)

    assert_equal 3, ranked_item.reload.priority_position
    assert_equal 4, unranked_item.reload.priority_position
  end

  test "does not re-promote already ranked item with tmux session" do
    ranked_item = @project.work_items.create!(
      branch_name: "already-ranked",
      title: "Already ranked",
      priority_position: 2,
      worktree_path: "/work/already-ranked",
      gh_pr_state: "open"
    )

    TmuxSyncJob.define_method(:tmux_sessions) { { ranked_item.id => "session-1" } }

    @job.perform(@project)

    assert_equal 2, ranked_item.reload.priority_position
  end

  test "promotes multiple tmux items with sequential positions" do
    @project.work_items.create!(
      branch_name: "existing-ranked",
      title: "Existing",
      priority_position: 1,
      gh_pr_state: "open"
    )
    item_a = @project.work_items.create!(
      branch_name: "tmux-a",
      title: "Tmux A",
      priority_position: nil,
      worktree_path: "/work/tmux-a",
      gh_pr_state: "open"
    )
    item_b = @project.work_items.create!(
      branch_name: "tmux-b",
      title: "Tmux B",
      priority_position: nil,
      worktree_path: "/work/tmux-b",
      gh_pr_state: "open"
    )

    TmuxSyncJob.define_method(:tmux_sessions) { { item_a.id => "sess-a", item_b.id => "sess-b" } }

    @job.perform(@project)

    positions = [item_a.reload.priority_position, item_b.reload.priority_position].sort
    assert_equal [2, 3], positions
  end

  test "broadcasts cells for all active items after sync" do
    item = @project.work_items.create!(
      branch_name: "feature-a",
      title: "Feature A",
      gh_pr_number: 10,
      gh_pr_state: "open",
      priority_position: 1,
      worktree_path: "/work/feature-a"
    )

    broadcast_calls = []
    original = Turbo::StreamsChannel.method(:broadcast_replace_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_replace_to) do |*args, **kwargs|
      broadcast_calls << { args: args, kwargs: kwargs }
    end

    @job.perform(@project)

    targets = broadcast_calls.map { |c| c[:kwargs][:target] }
    assert_includes targets, "work_item_#{item.id}_tmux"
    assert_includes targets, "work_item_#{item.id}_pr"
    assert_includes targets, "work_item_#{item.id}_issue"
    assert_includes targets, "work_item_#{item.id}_status"
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_replace_to, original)
  end

  test "does not broadcast for archived items" do
    @project.work_items.create!(
      branch_name: "archived-feature",
      title: "Archived",
      archived: true,
      priority_position: nil
    )

    broadcast_calls = []
    original = Turbo::StreamsChannel.method(:broadcast_replace_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_replace_to) do |*args, **kwargs|
      broadcast_calls << { args: args, kwargs: kwargs }
    end

    @job.perform(@project)

    cell_broadcasts = broadcast_calls.reject { |c| c[:kwargs][:target] == "dangling-sessions" }
    assert_empty cell_broadcasts
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_replace_to, original)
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
