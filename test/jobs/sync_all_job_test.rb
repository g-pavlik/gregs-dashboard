require "test_helper"

class SyncAllJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include WorkItemTestHelper

  setup do
    @project = create_project(path: "/work/gregs-project-dashboard")
    @job = SyncAllJob.new

    # Stub GithubSyncJob to no-op
    @original_github_perform = GithubSyncJob.instance_method(:perform)
    GithubSyncJob.define_method(:perform) { |_project| }
  end

  teardown do
    GithubSyncJob.define_method(:perform, @original_github_perform)
  end

  test "link_stacks sets parent when gh_pr_base_branch matches another item's branch" do
    main_branch = @project.main_branch
    parent_item = create_work_item_with_branch(
      project: @project, branch_name: "feature-main",
      title: "Main Feature", gh_pr_base_branch: main_branch, gh_pr_state: "open"
    )
    child_item = create_work_item_with_branch(
      project: @project, branch_name: "feature-sub",
      title: "Sub Feature", gh_pr_base_branch: "feature-main", gh_pr_state: "open"
    )

    @job.perform(@project)

    child_item.reload
    assert_equal parent_item, child_item.parent
    assert_nil parent_item.reload.parent
  end

  test "link_stacks clears ancestry when base branch becomes main" do
    main_branch = @project.main_branch
    parent_item = create_work_item_with_branch(
      project: @project, branch_name: "feature-main",
      title: "Main Feature", gh_pr_base_branch: main_branch, gh_pr_state: "open"
    )
    child_item = create_work_item_with_branch(
      project: @project, branch_name: "feature-sub",
      title: "Sub Feature", gh_pr_base_branch: "feature-main", gh_pr_state: "open",
      parent: parent_item
    )

    # Now update the child's branch to target main instead
    child_item.branches.first.update!(gh_pr_base_branch: main_branch)

    @job.perform(@project)

    child_item.reload
    assert_nil child_item.parent
  end

  test "schedules WorkItemSyncJob for ranked active items" do
    ranked = create_work_item_with_branch(
      project: @project, branch_name: "ranked-item",
      title: "Ranked", gh_pr_number: 1, gh_pr_state: "open", priority_position: 2
    )
    create_work_item_with_branch(
      project: @project, branch_name: "unranked-item",
      title: "Unranked", gh_pr_number: 2, gh_pr_state: "open", priority_position: nil
    )
    create_work_item_with_branch(
      project: @project, branch_name: "archived-ranked",
      title: "Archived", gh_pr_number: 3, gh_pr_state: "open",
      priority_position: 1, archived: true
    )

    @job.perform(@project)

    assert_enqueued_with(job: WorkItemSyncJob, args: [ranked.id])

    enqueued_item_ids = enqueued_jobs.select { |j| j["job_class"] == "WorkItemSyncJob" }
      .map { |j| j["arguments"].first }
    assert_equal [ranked.id], enqueued_item_ids
  end

  test "promotes unranked tmux item and bubbles it above non-tmux ranked items" do
    ranked_item = create_work_item_with_branch(
      project: @project, branch_name: "ranked-feature",
      title: "Ranked", priority_position: 3,
      worktree_path: "/work/ranked", gh_pr_state: "open"
    )
    unranked_item = create_work_item_with_branch(
      project: @project, branch_name: "unranked-feature",
      title: "Unranked with tmux", priority_position: nil,
      worktree_path: "/work/unranked", gh_pr_state: "open",
      tmux_session: "session-1"
    )

    @job.perform(@project)

    assert_equal 1, unranked_item.reload.priority_position  # tmux bubbles to top
    assert_equal 2, ranked_item.reload.priority_position
  end

  test "does not re-promote already ranked item with tmux session" do
    ranked_item = create_work_item_with_branch(
      project: @project, branch_name: "already-ranked",
      title: "Already ranked", priority_position: 2,
      worktree_path: "/work/already-ranked", gh_pr_state: "open",
      tmux_session: "session-1"
    )

    @job.perform(@project)

    assert_equal 1, ranked_item.reload.priority_position
  end

  test "promotes multiple tmux items with sequential positions" do
    create_work_item_with_branch(
      project: @project, branch_name: "existing-ranked",
      title: "Existing", priority_position: 1, gh_pr_state: "open"
    )
    item_a = create_work_item_with_branch(
      project: @project, branch_name: "tmux-a",
      title: "Tmux A", priority_position: nil,
      worktree_path: "/work/tmux-a", gh_pr_state: "open",
      tmux_session: "sess-a"
    )
    item_b = create_work_item_with_branch(
      project: @project, branch_name: "tmux-b",
      title: "Tmux B", priority_position: nil,
      worktree_path: "/work/tmux-b", gh_pr_state: "open",
      tmux_session: "sess-b"
    )

    @job.perform(@project)

    positions = [item_a.reload.priority_position, item_b.reload.priority_position].sort
    assert_equal [1, 2], positions  # tmux items bubble above non-tmux "Existing"
  end

  test "broadcasts refresh after sync" do
    create_work_item_with_branch(
      project: @project, branch_name: "feature-a",
      title: "Feature A", gh_pr_number: 10, gh_pr_state: "open",
      priority_position: 1, worktree_path: "/work/feature-a"
    )

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@project)

    assert_equal 1, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
  end

  test "does not archive item with merged PR when worktree present" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feat-done", title: "Done Feature",
      gh_pr_number: 50, gh_pr_state: "merged", worktree_path: "/work/feat-done"
    )

    @job.perform(@project)

    assert_not item.reload.archived
  end

  test "archives item with merged PR when worktree removed" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feat-done", title: "Done Feature",
      gh_pr_number: 50, gh_pr_state: "merged", worktree_path: nil
    )

    @job.perform(@project)

    assert item.reload.archived
  end

  test "does not archive branch-only item with no PR or issue" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feat-wip", title: "WIP Feature"
    )

    @job.perform(@project)

    assert_not item.reload.archived
  end

  test "GithubSyncJob runs on first sync" do
    Rails.cache.clear
    github_call_count = 0
    GithubSyncJob.define_method(:perform) { |_project| github_call_count += 1 }

    @job.perform(@project)

    assert_equal 1, github_call_count
  end

  test "GithubSyncJob skipped when recently synced" do
    Rails.cache.clear
    github_call_count = 0
    GithubSyncJob.define_method(:perform) { |_project| github_call_count += 1 }

    @job.perform(@project)
    @job.perform(@project)

    assert_equal 1, github_call_count
  end

  test "rank_stacks assigns sequential positions to stack children" do
    main_branch = @project.main_branch
    parent_item = create_work_item_with_branch(
      project: @project, branch_name: "stack-root",
      title: "Stack Root", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 2
    )
    other_item = create_work_item_with_branch(
      project: @project, branch_name: "other-ranked",
      title: "Other", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 1
    )
    child_item = create_work_item_with_branch(
      project: @project, branch_name: "stack-child",
      title: "Stack Child", gh_pr_base_branch: "stack-root", gh_pr_state: "open"
    )
    grandchild_item = create_work_item_with_branch(
      project: @project, branch_name: "stack-grandchild",
      title: "Stack Grandchild", gh_pr_base_branch: "stack-child", gh_pr_state: "open"
    )

    @job.perform(@project)

    # other=1, parent=2, child=3, grandchild=4
    assert_equal 1, other_item.reload.priority_position
    assert_equal 2, parent_item.reload.priority_position
    assert_equal 3, child_item.reload.priority_position
    assert_equal 4, grandchild_item.reload.priority_position
  end

  test "rank_stacks pushes non-stack items after stack" do
    main_branch = @project.main_branch
    stack_root = create_work_item_with_branch(
      project: @project, branch_name: "stack-a",
      title: "Stack A", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 1
    )
    after_stack = create_work_item_with_branch(
      project: @project, branch_name: "solo",
      title: "Solo", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 2
    )
    stack_child = create_work_item_with_branch(
      project: @project, branch_name: "stack-b",
      title: "Stack B", gh_pr_base_branch: "stack-a", gh_pr_state: "open"
    )

    @job.perform(@project)

    assert_equal 1, stack_root.reload.priority_position
    assert_equal 2, stack_child.reload.priority_position
    assert_equal 3, after_stack.reload.priority_position
  end

  test "rank_stacks bubbles tmux-active items above non-tmux items" do
    item1 = create_work_item_with_branch(
      project: @project, branch_name: "no-tmux-1",
      title: "No Tmux 1", priority_position: 1, gh_pr_state: "open"
    )
    item2 = create_work_item_with_branch(
      project: @project, branch_name: "has-tmux",
      title: "Has Tmux", priority_position: 2, gh_pr_state: "open",
      worktree_path: "/work/has-tmux", tmux_session: "sess-1"
    )
    item3 = create_work_item_with_branch(
      project: @project, branch_name: "no-tmux-2",
      title: "No Tmux 2", priority_position: 3, gh_pr_state: "open"
    )
    item4 = create_work_item_with_branch(
      project: @project, branch_name: "also-tmux",
      title: "Also Tmux", priority_position: 4, gh_pr_state: "open",
      worktree_path: "/work/also-tmux", tmux_session: "sess-2"
    )

    @job.perform(@project)

    # tmux items bubble up but preserve relative order among themselves
    assert_equal 1, item2.reload.priority_position  # was 2, has tmux
    assert_equal 2, item4.reload.priority_position  # was 4, has tmux
    assert_equal 3, item1.reload.priority_position  # was 1, no tmux
    assert_equal 4, item3.reload.priority_position  # was 3, no tmux
  end

  test "rank_stacks sinks merged-only roots below live roots" do
    main_branch = @project.main_branch
    merged_parent = create_work_item_with_branch(
      project: @project, branch_name: "parent-merged",
      title: "Merged Parent", gh_pr_base_branch: main_branch, gh_pr_state: "merged",
      priority_position: 1
    )
    former_child = create_work_item_with_branch(
      project: @project, branch_name: "former-child",
      title: "Former Child", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 2
    )

    @job.perform(@project)

    assert_equal 1, former_child.reload.priority_position
    assert_equal 2, merged_parent.reload.priority_position
  end

  test "rank_stacks does not sink merged root that still has live children" do
    main_branch = @project.main_branch
    merged_root = create_work_item_with_branch(
      project: @project, branch_name: "merged-root",
      title: "Merged Root", gh_pr_base_branch: main_branch, gh_pr_state: "merged",
      priority_position: 1
    )
    live_child = create_work_item_with_branch(
      project: @project, branch_name: "live-child",
      title: "Live Child", gh_pr_base_branch: "merged-root", gh_pr_state: "open",
      priority_position: 2, parent: merged_root
    )
    other_live = create_work_item_with_branch(
      project: @project, branch_name: "other-live",
      title: "Other Live", gh_pr_base_branch: main_branch, gh_pr_state: "open",
      priority_position: 3
    )

    @job.perform(@project)

    # Merged root keeps the top because its subtree still has a live child.
    assert_equal 1, merged_root.reload.priority_position
    assert_equal 2, live_child.reload.priority_position
    assert_equal 3, other_live.reload.priority_position
  end

  test "rank_stacks preserves order among items with same tmux status" do
    item1 = create_work_item_with_branch(
      project: @project, branch_name: "tmux-a",
      title: "Tmux A", priority_position: 1, gh_pr_state: "open",
      worktree_path: "/work/a", tmux_session: "sess-a"
    )
    item2 = create_work_item_with_branch(
      project: @project, branch_name: "tmux-b",
      title: "Tmux B", priority_position: 2, gh_pr_state: "open",
      worktree_path: "/work/b", tmux_session: "sess-b"
    )
    item3 = create_work_item_with_branch(
      project: @project, branch_name: "no-tmux",
      title: "No Tmux", priority_position: 3, gh_pr_state: "open"
    )

    @job.perform(@project)

    # Order preserved: both tmux items keep relative order
    assert_equal 1, item1.reload.priority_position
    assert_equal 2, item2.reload.priority_position
    assert_equal 3, item3.reload.priority_position
  end

  test "link_stacks ignores items with no matching parent branch" do
    create_work_item_with_branch(
      project: @project, branch_name: "feature-orphan",
      title: "Orphan", gh_pr_base_branch: "nonexistent-branch", gh_pr_state: "open"
    )

    @job.perform(@project)

    branch = find_branch(@project, "feature-orphan")
    assert_nil branch.work_item.parent
  end
end
