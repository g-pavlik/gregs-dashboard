require "test_helper"

class ProcessHookJobTest < ActiveSupport::TestCase
  include TestAccountHelper

  REMOTE = "git@github.com:Org/test-repo.git"

  setup do
    @account = current_account
    @project = create_project(
      path: "/work/test-repo",
      github_repo: "Org/test-repo"
    )
    @job = ProcessHookJob.new
  end

  # ─── Tmux ──────────────────────────────────────────────────────────

  test "tmux: sets tmux_session on matching branch" do
    item = @project.work_items.create!(title: "Feature")
    branch = item.branches.create!(project: @project, branch_name: "feature", worktree_path: "/work/wt")

    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "my-sess", "path" => "/work/wt", "branch" => "feature", "remote" => REMOTE }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal "my-sess", branch.reload.tmux_session
  end

  test "tmux: creates work item for unknown branch" do
    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "sess", "path" => "/work/new-wt", "branch" => "123-new-feature", "remote" => REMOTE }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    wib = @project.work_item_branches.find_by(branch_name: "123-new-feature")
    assert_not_nil wib
    assert_equal "New Feature", wib.work_item.title
    assert_equal "sess", wib.tmux_session
  end

  test "tmux: clears sessions not in active list" do
    item = @project.work_items.create!(title: "Old")
    branch = item.branches.create!(project: @project, branch_name: "old", worktree_path: "/work/old", tmux_session: "stale")

    # Send empty sessions with a remote so the project is found
    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "active", "path" => "/work/wt", "branch" => "other", "remote" => REMOTE }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_nil branch.reload.tmux_session
  end

  test "tmux: promotes unranked items with tmux sessions to ranked list" do
    item = @project.work_items.create!(title: "Unranked")
    item.branches.create!(project: @project, branch_name: "unranked-feat", worktree_path: "/work/wt")
    assert_nil item.priority_position

    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "sess", "path" => "/work/wt", "branch" => "unranked-feat", "remote" => REMOTE }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal 1, item.reload.priority_position
  end

  test "tmux: groups sessions by repo and creates separate projects" do
    @job.perform(@account.id, "tmux", {
      "sessions" => [
        { "name" => "s1", "path" => "/work/wt1", "branch" => "feat-a", "remote" => "git@github.com:Org/repo-a.git" },
        { "name" => "s2", "path" => "/work/wt2", "branch" => "feat-b", "remote" => "git@github.com:Org/repo-b.git" }
      ],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert @account.projects.exists?(github_repo: "Org/repo-a")
    assert @account.projects.exists?(github_repo: "Org/repo-b")
  end

  test "tmux: skips sessions without remote" do
    @job.perform(@account.id, "tmux", {
      "sessions" => [
        { "name" => "s1", "path" => "/work/wt", "branch" => "no-remote-feat" }
      ],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal "skipped", HookEvent.last.status
  end

  test "tmux: auto-creates project from remote" do
    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "s", "path" => "/work/new", "branch" => "feat", "remote" => "git@github.com:Org/new-repo.git", "repo_path" => "/work/new" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    project = @account.projects.find_by(github_repo: "Org/new-repo")
    assert_not_nil project
    assert_equal "/work/new", project.path
    assert_equal "Org/new-repo", project.name
    assert project.visible?
  end

  test "tmux: logs event on success" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@account.id, "tmux", {
        "sessions" => [{ "name" => "s", "path" => "/work/wt", "branch" => "feat", "remote" => REMOTE }],
        "_ip" => "127.0.0.1"
      }, "127.0.0.1")
    end

    assert_equal "ok", HookEvent.last.status
  end

  test "tmux: re-ranks immediately so stopped item slots after tmux-active items" do
    stopped = @project.work_items.create!(title: "Stopped", priority_position: 1)
    stopped.branches.create!(project: @project, branch_name: "stopped-feat", worktree_path: "/work/a", tmux_session: "dead-sess")
    active = @project.work_items.create!(title: "Active", priority_position: 2)
    active.branches.create!(project: @project, branch_name: "active-feat", worktree_path: "/work/b", tmux_session: "live-sess")

    @job.perform(@account.id, "tmux", {
      "sessions" => [{ "name" => "live-sess", "path" => "/work/b", "branch" => "active-feat", "remote" => REMOTE }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal 1, active.reload.priority_position
    assert_equal 2, stopped.reload.priority_position
  end

  # ─── Git ───────────────────────────────────────────────────────────

  test "git: creates work item for new branch" do
    @job.perform(@account.id, "git", {
      "repo_path" => "/work/test-repo",
      "remote" => REMOTE,
      "branch" => "new-feat",
      "worktrees" => [{ "branch" => "new-feat", "path" => "/work/new-wt" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    wib = @project.work_item_branches.find_by(branch_name: "new-feat")
    assert_not_nil wib
    assert_equal "/work/new-wt", wib.worktree_path
  end

  test "git: updates worktree_path for existing branch" do
    item = @project.work_items.create!(title: "Existing")
    branch = item.branches.create!(project: @project, branch_name: "existing", worktree_path: nil)

    @job.perform(@account.id, "git", {
      "repo_path" => "/work/test-repo",
      "remote" => REMOTE,
      "worktrees" => [{ "branch" => "existing", "path" => "/work/new-wt" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal "/work/new-wt", branch.reload.worktree_path
  end

  test "git: clears worktree for branches no longer checked out" do
    item = @project.work_items.create!(title: "Old")
    branch = item.branches.create!(project: @project, branch_name: "old", worktree_path: "/work/old-wt")

    @job.perform(@account.id, "git", {
      "repo_path" => "/work/test-repo",
      "remote" => REMOTE,
      "worktrees" => [{ "branch" => "other", "path" => "/work/other" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_nil branch.reload.worktree_path
  end

  test "git: auto-creates project from remote" do
    @job.perform(@account.id, "git", {
      "repo_path" => "/work/brand-new",
      "remote" => "git@github.com:Org/brand-new.git",
      "worktrees" => [{ "branch" => "feat", "path" => "/work/brand-new" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    project = @account.projects.find_by(github_repo: "Org/brand-new")
    assert_not_nil project
    assert_equal "ok", HookEvent.last.status
  end

  test "git: skips when no remote and no matching project" do
    @job.perform(@account.id, "git", {
      "repo_path" => "/work/local-only",
      "worktrees" => [],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal "skipped", HookEvent.last.status
  end

  # ─── Ping ──────────────────────────────────────────────────────────

  test "ping logs event" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@account.id, "ping", { "_ip" => "127.0.0.1" }, "127.0.0.1")
    end

    event = HookEvent.last
    assert_equal "ping", event.hook_type
    assert_equal "ok", event.status
    assert_includes event.action_list, "Pong"
  end
end
