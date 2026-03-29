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

  test "importance_score increments for branch, worktree, tmux" do
    item = WorkItem.create!(project: @project, branch_name: "feat", title: "Branch only")
    assert_equal 1, item.importance_score

    item.update!(worktree_path: "/work/feat")
    assert_equal 2, item.importance_score

    assert_equal 3, item.importance_score({ item.id => "feat" })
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
