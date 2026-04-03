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

  test "clears worktree_path for branches no longer checked out" do
    item = create_work_item_with_branch(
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

  test "sets worktree_path for branches not in top branches" do
    item = create_work_item_with_branch(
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

  test "clears worktree_path for branches not in top branches when worktree removed" do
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

  test "attaches new branch to existing work item when worktree matches" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "old-branch",
      title: "Reused Worktree", worktree_path: "/work/my-worktree"
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "new-branch\n"
      elsif cmd.include?("worktree list")
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

          worktree /work/my-worktree
          branch refs/heads/new-branch

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    new_branch = find_branch(@project, "new-branch")
    assert_not_nil new_branch
    assert_equal item, new_branch.work_item
    assert_equal "/work/my-worktree", new_branch.worktree_path
    assert_equal 2, item.branches.count
  end
end
