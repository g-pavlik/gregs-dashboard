require "test_helper"

class WorkItemTest < ActiveSupport::TestCase
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")
  end

  test "belongs to project" do
    item = WorkItem.new(project: @project, title: "Test")
    assert item.valid?
    assert_equal @project, item.project
  end

  test "requires project" do
    item = WorkItem.new
    assert_not item.valid?
    assert_includes item.errors[:project], "must exist"
  end

  test "active scope excludes archived" do
    active = @project.work_items.create!(title: "Active")
    archived = @project.work_items.create!(title: "Archived", archived: true)

    assert_includes WorkItem.active, active
    assert_not_includes WorkItem.active, archived
  end

  test "ranked scope returns items ordered by priority_position" do
    second = @project.work_items.create!(title: "B", priority_position: 2)
    first = @project.work_items.create!(title: "A", priority_position: 1)
    @project.work_items.create!(title: "C", priority_position: nil)

    ranked = WorkItem.ranked.to_a
    assert_equal [first, second], ranked
  end

  test "unranked scope returns items without priority" do
    @project.work_items.create!(title: "A", priority_position: 1)
    unranked = @project.work_items.create!(title: "B", priority_position: nil)

    assert_equal [unranked], WorkItem.unranked.to_a
  end

  test "archived defaults to false" do
    item = WorkItem.new
    assert_equal false, item.archived
  end

  test "ancestry: parent-child relationship" do
    parent = @project.work_items.create!(title: "Parent")
    child = @project.work_items.create!(title: "Child", parent: parent)

    assert_equal parent, child.parent
    assert_includes parent.children, child
    assert child.is_childless?
    assert_not parent.is_childless?
  end

  test "ancestry: roots scope excludes children" do
    parent = @project.work_items.create!(title: "Parent")
    @project.work_items.create!(title: "Child", parent: parent)
    standalone = @project.work_items.create!(title: "Standalone")

    roots = WorkItem.roots.to_a
    assert_includes roots, parent
    assert_includes roots, standalone
    assert_equal 2, roots.size
  end

  test "compute_importance_score with no signals is 0" do
    item = WorkItem.new(project: @project, title: "Bare")
    assert_equal 0, item.compute_importance_score
  end

  test "compute_importance_score weights branch=1, worktree=2, tmux=4" do
    item = create_work_item_with_branch(project: @project, branch_name: "feat", title: "Branch only")
    assert_equal 1, item.compute_importance_score

    item.branches.first.update!(worktree_path: "/work/feat")
    assert_equal 3, item.reload.compute_importance_score

    item.branches.first.update!(tmux_session: "my-session")
    assert_equal 7, item.reload.compute_importance_score
  end

  test "compute_importance_score includes gh_issue_number (+1)" do
    item = @project.work_items.create!(title: "Issue only", gh_issue_number: 123)
    assert_equal 1, item.compute_importance_score
  end

  test "compute_importance_score includes gh_pr_number (+3)" do
    item = create_work_item_with_branch(project: @project, branch_name: "pr-branch", title: "With PR", gh_pr_number: 456)
    assert_equal 4, item.compute_importance_score  # branch(1) + pr(3)
  end

  test "compute_importance_score penalizes merged-only items below zero" do
    item = create_work_item_with_branch(project: @project, branch_name: "done", title: "Merged", gh_pr_number: 1, gh_pr_state: "merged")
    assert_operator item.compute_importance_score, :<, 0
  end

  test "compute_importance_score: merged penalty does not apply when open PR exists" do
    item = create_work_item_with_branch(project: @project, branch_name: "old", title: "Mixed", gh_pr_number: 1, gh_pr_state: "merged")
    item.branches.create!(project: @project, branch_name: "new", gh_pr_number: 2, gh_pr_state: "open")
    assert_operator item.compute_importance_score, :>, 0
  end

  test "compute_importance_score: PR item ranks above bare worktree" do
    pr_item = create_work_item_with_branch(project: @project, branch_name: "pr-feat", title: "PR", gh_pr_number: 100)
    wt_item = create_work_item_with_branch(project: @project, branch_name: "wt-feat", title: "WT", worktree_path: "/work/wt")

    assert_operator pr_item.compute_importance_score, :>, wt_item.compute_importance_score
  end

  test "refresh_importance_score! persists computed score to DB" do
    item = create_work_item_with_branch(project: @project, branch_name: "feat", title: "Test", worktree_path: "/work/feat", gh_pr_number: 1)
    assert_equal 0, item.importance_score  # default

    item.refresh_importance_score!
    assert_equal 6, item.reload.importance_score  # branch(1) + worktree(2) + pr(3)
  end

  test "display_pr_state returns nil when no branches" do
    item = @project.work_items.create!(title: "No branches")
    assert_nil item.display_pr_state
  end

  test "display_pr_state returns open when any branch has open PR" do
    item = create_work_item_with_branch(project: @project, branch_name: "a", title: "Multi", gh_pr_state: "merged")
    item.branches.create!(project: @project, branch_name: "b", gh_pr_state: "open")
    assert_equal "open", item.display_pr_state
  end

  test "display_pr_state returns merged when all merged" do
    item = create_work_item_with_branch(project: @project, branch_name: "a", title: "Merged", gh_pr_state: "merged")
    assert_equal "merged", item.display_pr_state
  end

  test "work_item_branch relative_worktree_path" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feat",
      title: "Test", worktree_path: "/work/gregs-project-dashboard/worktrees/feat"
    )
    assert_equal "worktrees/feat", item.branches.first.relative_worktree_path(@project.path)
  end

  test "work_item_branch relative_worktree_path returns nil when blank" do
    item = create_work_item_with_branch(project: @project, branch_name: "feat", title: "Test")
    assert_nil item.branches.first.relative_worktree_path(@project.path)
  end

  test "touching project on save" do
    item = @project.work_items.create!(title: "Touch")
    old_updated_at = @project.reload.updated_at

    travel 1.second do
      item.update!(title: "Updated")
      assert_operator @project.reload.updated_at, :>, old_updated_at
    end
  end

  test "same branch can exist on different work items" do
    item1 = create_work_item_with_branch(project: @project, branch_name: "shared", title: "First")
    item2 = @project.work_items.create!(title: "Second")
    assert_nothing_raised do
      item2.branches.create!(project: @project, branch_name: "shared")
    end
    assert_equal 2, @project.work_item_branches.where(branch_name: "shared").count
  end

  test "same branch cannot appear twice on the same work item" do
    item = create_work_item_with_branch(project: @project, branch_name: "dupe", title: "First")
    assert_raises(ActiveRecord::RecordInvalid) do
      item.branches.create!(project: @project, branch_name: "dupe")
    end
  end
end
