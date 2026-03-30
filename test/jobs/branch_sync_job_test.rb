require "test_helper"

class BranchSyncJobTest < ActiveSupport::TestCase
  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo")
    @project.define_singleton_method(:main_branch) { "main" }
    @job = BranchSyncJob.new
  end

  test "creates work items from branches" do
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

    login_item = @project.work_items.find_by(branch_name: "feature-login")
    assert_equal "Feature Login", login_item.title
    assert_equal "/work/test-repo-feature-login", login_item.worktree_path

    bug_item = @project.work_items.find_by(branch_name: "123-fix-bug")
    assert_equal "Fix Bug", bug_item.title
    assert_nil bug_item.worktree_path
  end

  test "clears worktree_path for branches no longer checked out" do
    # Pre-existing item with a worktree
    item = @project.work_items.create!(
      branch_name: "old-branch",
      title: "Old",
      worktree_path: "/work/old-worktree"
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

    item.reload
    assert_nil item.worktree_path
  end

  test "sets worktree_path for items not in top branches" do
    # Pre-existing item created by GithubSyncJob (not in top branches)
    item = @project.work_items.create!(
      branch_name: "7548-neutral-token-defs",
      title: "Neutral Token Defs",
      gh_pr_number: 7774,
      gh_pr_state: "open",
      worktree_path: nil
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        # Only recent branches — 7548-neutral-token-defs is NOT here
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

    item.reload
    assert_equal "/fh/7548-neutral-token-defs", item.worktree_path
  end

  test "clears worktree_path for items not in top branches when worktree removed" do
    item = @project.work_items.create!(
      branch_name: "old-feature",
      title: "Old Feature",
      worktree_path: "/work/old-feature"
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("for-each-ref")
        "new-branch\n"
      elsif cmd.include?("worktree list")
        # No worktree for old-feature anymore
        <<~PORCELAIN
          worktree /work/test-repo
          branch refs/heads/main

        PORCELAIN
      else
        ""
      end
    end

    @job.perform(@project)

    item.reload
    assert_nil item.worktree_path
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

    assert_nil @project.work_items.find_by(branch_name: "main")
    assert @project.work_items.find_by(branch_name: "feature")
  end
end
