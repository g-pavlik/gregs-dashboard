require "test_helper"

class WorkItemTest < ActiveSupport::TestCase
  setup do
    @project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")
  end

  test "belongs to project" do
    item = WorkItem.new(project: @project, branch_name: "test-branch", title: "Test")
    assert item.valid?
    assert_equal @project, item.project
  end

  test "requires project" do
    item = WorkItem.new(branch_name: "test-branch")
    assert_not item.valid?
    assert_includes item.errors[:project], "must exist"
  end

  test "active scope excludes archived" do
    active = WorkItem.create!(project: @project, branch_name: "active", title: "Active")
    archived = WorkItem.create!(project: @project, branch_name: "archived", title: "Archived", archived: true)

    assert_includes WorkItem.active, active
    assert_not_includes WorkItem.active, archived
  end

  test "ranked scope returns items ordered by priority_position" do
    second = WorkItem.create!(project: @project, branch_name: "b", title: "B", priority_position: 2)
    first = WorkItem.create!(project: @project, branch_name: "a", title: "A", priority_position: 1)
    WorkItem.create!(project: @project, branch_name: "c", title: "C", priority_position: nil)

    ranked = WorkItem.ranked.to_a
    assert_equal [first, second], ranked
  end

  test "unranked scope returns items without priority" do
    WorkItem.create!(project: @project, branch_name: "a", title: "A", priority_position: 1)
    unranked = WorkItem.create!(project: @project, branch_name: "b", title: "B", priority_position: nil)

    assert_equal [unranked], WorkItem.unranked.to_a
  end

  test "unique index on project_id and branch_name" do
    WorkItem.create!(project: @project, branch_name: "dupe", title: "First")
    assert_raises(ActiveRecord::RecordNotUnique) do
      WorkItem.create!(project: @project, branch_name: "dupe", title: "Second")
    end
  end

  test "archived defaults to false" do
    item = WorkItem.new
    assert_equal false, item.archived
  end

  test "ancestry: parent-child relationship" do
    parent = WorkItem.create!(project: @project, branch_name: "feature-main", title: "Parent")
    child = WorkItem.create!(project: @project, branch_name: "feature-sub", title: "Child", parent: parent)

    assert_equal parent, child.parent
    assert_includes parent.children, child
    assert child.is_childless?
    assert_not parent.is_childless?
  end

  test "ancestry: roots scope excludes children" do
    parent = WorkItem.create!(project: @project, branch_name: "feature-main", title: "Parent")
    WorkItem.create!(project: @project, branch_name: "feature-sub", title: "Child", parent: parent)
    standalone = WorkItem.create!(project: @project, branch_name: "standalone", title: "Standalone")

    roots = WorkItem.roots.to_a
    assert_includes roots, parent
    assert_includes roots, standalone
    assert_equal 2, roots.size
  end

  test "importance_score with no signals is 0" do
    item = WorkItem.new(project: @project, title: "Bare")
    assert_equal 0, item.importance_score
  end

  test "importance_score weights branch=1, worktree=2, tmux=4" do
    item = WorkItem.create!(project: @project, branch_name: "feat", title: "Branch only")
    assert_equal 1, item.importance_score

    item.update!(worktree_path: "/work/feat")
    assert_equal 3, item.importance_score

    assert_equal 7, item.importance_score({ item.id => "feat" })
  end

  test "importance_score includes gh_issue_number (+1)" do
    item = WorkItem.create!(project: @project, title: "Issue only", gh_issue_number: 123)
    assert_equal 1, item.importance_score
  end

  test "importance_score includes gh_pr_number (+3)" do
    item = WorkItem.create!(project: @project, branch_name: "pr-branch", title: "With PR", gh_pr_number: 456)
    assert_equal 4, item.importance_score  # branch(1) + pr(3)
  end

  test "importance_score: PR item ranks above bare worktree" do
    pr_item = WorkItem.create!(project: @project, branch_name: "pr-feat", title: "PR", gh_pr_number: 100)
    wt_item = WorkItem.create!(project: @project, branch_name: "wt-feat", title: "WT", worktree_path: "/work/wt")

    assert_operator pr_item.importance_score, :>, wt_item.importance_score
  end

  test "relative_worktree_path returns path relative to project" do
    item = WorkItem.new(project: @project, worktree_path: "/work/gregs-project-dashboard/worktrees/feat", title: "Test")
    assert_equal "worktrees/feat", item.relative_worktree_path
  end

  test "relative_worktree_path returns nil when worktree_path is blank" do
    item = WorkItem.new(project: @project, title: "Test")
    assert_nil item.relative_worktree_path
  end

  test "relative_worktree_path handles sibling directories" do
    item = WorkItem.new(project: @project, worktree_path: "/work/other-project", title: "Test")
    assert_equal "../other-project", item.relative_worktree_path
  end

  test "relative_worktree_path when worktree equals project path returns dot" do
    item = WorkItem.new(project: @project, worktree_path: "/work/gregs-project-dashboard", title: "Test")
    assert_equal ".", item.relative_worktree_path
  end

  test "touching project on save" do
    item = WorkItem.create!(project: @project, branch_name: "touch-test", title: "Touch")
    old_updated_at = @project.reload.updated_at

    travel 1.second do
      item.update!(title: "Updated")
      assert_operator @project.reload.updated_at, :>, old_updated_at
    end
  end
end
