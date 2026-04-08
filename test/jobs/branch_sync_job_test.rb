require "test_helper"

class BranchSyncJobTest < ActiveSupport::TestCase
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo")
    @project.define_singleton_method(:main_branch) { "main" }
    @job = BranchSyncJob.new
  end

  test "creates work items with branches from git" do
    branch_output = "feature-login\n123-fix-bug\n"
    worktree_output = <<~PORCELAIN
      worktree /work/test-repo
      branch refs/heads/main

      worktree /work/test-repo-feature-login
      branch refs/heads/feature-login

    PORCELAIN

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        branch_output
      elsif cmd.include?("worktree list")
        worktree_output
      else
        ""
      end
    end

    @job.perform(@project)

    assert_equal 2, @project.work_items.count

    login_branch = find_branch(@project, "feature-login")
    assert_not_nil login_branch
    assert_equal "Feature Login", login_branch.work_item.title
    assert_equal "/work/test-repo-feature-login", login_branch.worktree_path

    bug_branch = find_branch(@project, "123-fix-bug")
    assert_not_nil bug_branch
    assert_equal "Fix Bug", bug_branch.work_item.title
    assert_nil bug_branch.worktree_path
  end

  test "clears worktree_path when branch no longer checked out" do
    create_work_item_with_branch(
      project: @project, branch_name: "old-branch",
      title: "Old", worktree_path: "/work/old-worktree"
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "new-branch\n"
      elsif cmd.include?("worktree list")
        ""
      else
        ""
      end
    end

    @job.perform(@project)

    assert_nil find_branch(@project, "old-branch").worktree_path
  end

  test "updates worktree_path for existing branch" do
    create_work_item_with_branch(
      project: @project, branch_name: "7548-neutral-token-defs",
      title: "Neutral Token Defs", gh_pr_number: 7774, gh_pr_state: "open",
      worktree_path: nil
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "feature-login\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/test-repo-feature-login
          branch refs/heads/feature-login

          worktree /fh/7548-neutral-token-defs
          branch refs/heads/7548-neutral-token-defs

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    assert_equal "/fh/7548-neutral-token-defs", find_branch(@project, "7548-neutral-token-defs").worktree_path
  end

  test "clears worktree_path when worktree removed" do
    create_work_item_with_branch(
      project: @project, branch_name: "old-feature",
      title: "Old Feature", worktree_path: "/work/old-feature"
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "new-branch\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    assert_nil find_branch(@project, "old-feature").worktree_path
  end

  test "excludes main branch" do
    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "main\nfeature\n"
      elsif cmd.include?("worktree list")
        ""
      else
        ""
      end
    end

    @job.perform(@project)

    assert_nil find_branch(@project, "main")
    assert_not_nil find_branch(@project, "feature")
  end

  test "switching worktree moves worktree_path to new branch and clears old" do
    item_a = create_work_item_with_branch(
      project: @project, branch_name: "branch-a",
      title: "Work Item A", worktree_path: "/work/my-worktree"
    )
    item_b = create_work_item_with_branch(
      project: @project, branch_name: "branch-b",
      title: "Work Item B", worktree_path: nil
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "branch-b\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/my-worktree
          branch refs/heads/branch-b

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    # branch-b gets the worktree, stays on its own work item
    item_b.reload
    assert_equal "/work/my-worktree", find_branch(@project, "branch-b").worktree_path
    assert_equal item_b, find_branch(@project, "branch-b").work_item

    # branch-a loses its worktree
    assert_nil find_branch(@project, "branch-a").reload.worktree_path
  end

  test "idempotent: re-running does not duplicate work items" do
    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "feature-a\nfeature-b\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/wt-a
          branch refs/heads/feature-a

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)
    assert_equal 2, @project.work_items.count

    @job.perform(@project)
    assert_equal 2, @project.work_items.count

    assert_equal "/work/wt-a", find_branch(@project, "feature-a").worktree_path
  end

  test "does not move existing branch to different work item" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "my-feature",
      title: "My Feature", worktree_path: nil
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "my-feature\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/some-worktree
          branch refs/heads/my-feature

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    # Branch stays on original work item, just gets worktree_path updated
    branch = find_branch(@project, "my-feature")
    assert_equal item, branch.work_item
    assert_equal "/work/some-worktree", branch.worktree_path
    assert_equal 1, @project.work_items.count
  end

  test "each branch gets its own work item" do
    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "branch-a\nbranch-b\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/wt
          branch refs/heads/branch-a

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    a = find_branch(@project, "branch-a")
    b = find_branch(@project, "branch-b")
    assert_not_equal a.work_item, b.work_item
    assert_equal "/work/wt", a.worktree_path
    assert_nil b.worktree_path
  end
end
