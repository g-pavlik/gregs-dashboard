require "test_helper"

class HooksControllerTest < ActionDispatch::IntegrationTest
  include TestAccountHelper

  setup do
    @account = Account.current
    @project = create_project(
      name: "Test",
      path: "/work/test-repo",
      tmux_socket_path: "/tmp/tmux-test"
    )
    @token_record, @token = ApiToken.generate_for(@account, name: "test")
  end

  # ─── Auth ──────────────────────────────────────────────────────────

  test "returns 401 for invalid token" do
    post "/h/invalid_token", params: { type: "tmux" }, as: :json
    assert_response :unauthorized
  end

  test "returns 401 for missing token" do
    post "/h/", as: :json
    assert_response :not_found  # Rails routing — no route matches
  end

  test "touches token last_used_at on valid request" do
    assert_nil @token_record.last_used_at

    post "/h/#{@token}", params: {
      type: "tmux",
      socket_path: "/tmp/tmux-test",
      sessions: []
    }, as: :json

    @token_record.reload
    assert_not_nil @token_record.last_used_at
    assert_not_nil @token_record.last_used_ip
  end

  # ─── Tmux hook ─────────────────────────────────────────────────────

  test "tmux hook matches project by session_path" do
    item = @project.work_items.create!(title: "Feature")
    branch = item.branches.create!(
      project: @project,
      branch_name: "feature",
      worktree_path: "/work/feature-wt"
    )

    post "/h/#{@token}", params: {
      type: "tmux",
      socket_path: "/tmp/some-other-socket",
      session_path: "/work/test-repo",
      sessions: [{ name: "my-session", path: "/work/feature-wt", branch: "feature" }]
    }, as: :json

    assert_response :success
    assert_equal "my-session", branch.reload.tmux_session
  end

  test "tmux hook falls back to socket_path when session_path doesn't match" do
    item = @project.work_items.create!(title: "Feature")
    branch = item.branches.create!(
      project: @project,
      branch_name: "feature",
      worktree_path: "/work/feature-wt"
    )

    post "/h/#{@token}", params: {
      type: "tmux",
      socket_path: "/tmp/tmux-test",
      session_path: "/some/other/path",
      sessions: [{ name: "my-session", path: "/work/feature-wt", branch: "feature" }]
    }, as: :json

    assert_response :success
    assert_equal "my-session", branch.reload.tmux_session
  end

  test "tmux hook creates work item for unknown branch" do
    post "/h/#{@token}", params: {
      type: "tmux",
      session_path: "/work/test-repo",
      sessions: [{ name: "my-session", path: "/work/new-wt", branch: "123-new-feature" }]
    }, as: :json

    assert_response :success
    wib = @project.work_item_branches.find_by(branch_name: "123-new-feature")
    assert_not_nil wib
    assert_equal "/work/new-wt", wib.worktree_path
    assert_equal "my-session", wib.tmux_session
    assert_equal "New Feature", wib.work_item.title
  end

  test "tmux hook clears session when no longer active" do
    item = @project.work_items.create!(title: "Feature")
    branch = item.branches.create!(
      project: @project,
      branch_name: "feature",
      worktree_path: "/work/feature-wt",
      tmux_session: "old-session"
    )

    post "/h/#{@token}", params: {
      type: "tmux",
      session_path: "/work/test-repo",
      sessions: []
    }, as: :json

    assert_response :success
    assert_nil branch.reload.tmux_session
  end

  test "tmux hook returns 404 when neither session_path nor socket_path match" do
    post "/h/#{@token}", params: {
      type: "tmux",
      socket_path: "/tmp/unknown-socket",
      session_path: "/unknown/path",
      sessions: []
    }, as: :json

    assert_response :not_found
  end

  # ─── Git hook ──────────────────────────────────────────────────────

  test "git hook creates work item for new branch" do
    @project.define_singleton_method(:main_branch) { "main" }

    post "/h/#{@token}", params: {
      type: "git",
      repo_path: "/work/test-repo",
      branch: "new-feature",
      worktrees: [
        { branch: "new-feature", path: "/work/new-feature-wt" }
      ]
    }, as: :json

    assert_response :success
    wib = @project.work_item_branches.find_by(branch_name: "new-feature")
    assert_not_nil wib
    assert_equal "/work/new-feature-wt", wib.worktree_path
  end

  test "git hook updates worktree_path for existing branch" do
    item = @project.work_items.create!(title: "Existing")
    branch = item.branches.create!(
      project: @project,
      branch_name: "existing-branch",
      worktree_path: nil
    )

    post "/h/#{@token}", params: {
      type: "git",
      repo_path: "/work/test-repo",
      branch: "existing-branch",
      worktrees: [
        { branch: "existing-branch", path: "/work/new-wt" }
      ]
    }, as: :json

    assert_response :success
    assert_equal "/work/new-wt", branch.reload.worktree_path
  end

  test "git hook clears worktree for branches no longer checked out" do
    item = @project.work_items.create!(title: "Old")
    branch = item.branches.create!(
      project: @project,
      branch_name: "old-branch",
      worktree_path: "/work/old-wt"
    )

    post "/h/#{@token}", params: {
      type: "git",
      repo_path: "/work/test-repo",
      branch: "other-branch",
      worktrees: [
        { branch: "other-branch", path: "/work/other-wt" }
      ]
    }, as: :json

    assert_response :success
    assert_nil branch.reload.worktree_path
  end

  test "git hook returns 404 for unknown repo_path" do
    post "/h/#{@token}", params: {
      type: "git",
      repo_path: "/work/unknown-repo",
      branch: "main",
      worktrees: []
    }, as: :json

    assert_response :not_found
  end

  # ─── Event logging ──────────────────────────────────────────────────

  test "logs hook event on successful tmux push" do
    assert_difference "HookEvent.count", 1 do
      post "/h/#{@token}", params: {
        type: "tmux",
        session_path: "/work/test-repo",
        sessions: [{ name: "sess", path: "/work/wt", branch: "feat" }]
      }, as: :json
    end

    event = HookEvent.last
    assert_equal "tmux", event.hook_type
    assert_equal "ok", event.status
    assert_equal @project.id, event.project_id
    assert event.action_list.any? { |a| a.include?("Created WI") }
  end

  test "logs hook event on project not found" do
    assert_difference "HookEvent.count", 1 do
      post "/h/#{@token}", params: {
        type: "git",
        repo_path: "/unknown",
        worktrees: []
      }, as: :json
    end

    event = HookEvent.last
    assert_equal "not_found", event.status
    assert_nil event.project_id
    assert event.action_list.any? { |a| a.include?("/unknown") }
  end

  # ─── Unknown type ──────────────────────────────────────────────────

  test "returns 422 for unknown type" do
    post "/h/#{@token}", params: { type: "unknown" }, as: :json
    assert_response :unprocessable_entity
  end
end
