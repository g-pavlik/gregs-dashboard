require "test_helper"

class ProcessHookJobTest < ActiveSupport::TestCase
  include TestAccountHelper

  setup do
    @account = current_account
    @project = create_project(
      name: "Test",
      path: "/work/test-repo",
      tmux_socket_path: "/tmp/tmux-test"
    )
    @job = ProcessHookJob.new
  end

  # ─── Tmux ──────────────────────────────────────────────────────────

  test "tmux: sets tmux_session on matching branch" do
    item = @project.work_items.create!(title: "Feature")
    branch = item.branches.create!(project: @project, branch_name: "feature", worktree_path: "/work/wt")

    @job.perform(@account.id, "tmux", {
      "session_path" => "/work/test-repo",
      "socket_path" => "/tmp/tmux-test",
      "sessions" => [{ "name" => "my-sess", "path" => "/work/wt", "branch" => "feature" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal "my-sess", branch.reload.tmux_session
  end

  test "tmux: creates work item for unknown branch" do
    @job.perform(@account.id, "tmux", {
      "session_path" => "/work/test-repo",
      "sessions" => [{ "name" => "sess", "path" => "/work/new-wt", "branch" => "123-new-feature" }],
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

    @job.perform(@account.id, "tmux", {
      "socket_path" => "/tmp/tmux-test",
      "sessions" => [],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_nil branch.reload.tmux_session
  end

  test "tmux: promotes unranked items with tmux sessions to ranked list" do
    item = @project.work_items.create!(title: "Unranked")
    item.branches.create!(project: @project, branch_name: "unranked-feat", worktree_path: "/work/wt")
    assert_nil item.priority_position

    @job.perform(@account.id, "tmux", {
      "session_path" => "/work/test-repo",
      "sessions" => [{ "name" => "sess", "path" => "/work/wt", "branch" => "unranked-feat" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_equal 1, item.reload.priority_position
  end

  test "tmux: skips sessions from foreign repos" do
    @project.update!(github_repo: "Org/main-repo")

    @job.perform(@account.id, "tmux", {
      "session_path" => "/work/test-repo",
      "sessions" => [
        { "name" => "s1", "path" => "/work/wt", "branch" => "my-feat", "remote" => "git@github.com:Org/main-repo.git" },
        { "name" => "s2", "path" => "/other", "branch" => "other-feat", "remote" => "git@github.com:Org/other-repo.git" }
      ],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert @project.work_item_branches.exists?(branch_name: "my-feat")
    assert_not @project.work_item_branches.exists?(branch_name: "other-feat")
  end

  test "tmux: processes sessions without remote (backwards compat)" do
    @project.update!(github_repo: "Org/main-repo")

    @job.perform(@account.id, "tmux", {
      "session_path" => "/work/test-repo",
      "sessions" => [
        { "name" => "s1", "path" => "/work/wt", "branch" => "no-remote-feat" }
      ],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert @project.work_item_branches.exists?(branch_name: "no-remote-feat")
  end

  test "tmux: logs event on success" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@account.id, "tmux", {
        "session_path" => "/work/test-repo",
        "sessions" => [{ "name" => "s", "path" => "/work/wt", "branch" => "feat" }],
        "_ip" => "127.0.0.1"
      }, "127.0.0.1")
    end

    event = HookEvent.last
    assert_equal "ok", event.status
    assert_equal @project.id, event.project_id
  end

  test "tmux: logs not_found when no project matches" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@account.id, "tmux", {
        "session_path" => "/unknown",
        "socket_path" => "/unknown",
        "sessions" => [],
        "_ip" => "127.0.0.1"
      }, "127.0.0.1")
    end

    assert_equal "not_found", HookEvent.last.status
  end

  # ─── Git ───────────────────────────────────────────────────────────

  test "git: creates work item for new branch" do
    @job.perform(@account.id, "git", {
      "repo_path" => "/work/test-repo",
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
      "worktrees" => [{ "branch" => "other", "path" => "/work/other" }],
      "_ip" => "127.0.0.1"
    }, "127.0.0.1")

    assert_nil branch.reload.worktree_path
  end

  test "git: logs not_found when no project matches" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@account.id, "git", {
        "repo_path" => "/unknown",
        "worktrees" => [],
        "_ip" => "127.0.0.1"
      }, "127.0.0.1")
    end

    assert_equal "not_found", HookEvent.last.status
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
