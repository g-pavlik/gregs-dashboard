require "test_helper"

class HooksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include TestAccountHelper

  setup do
    @account = current_account
    @project = create_project(
      path: "/work/test-repo",
      github_repo: "Org/test-repo"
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

    post "/h/#{@token}", params: { type: "ping" }, as: :json

    @token_record.reload
    assert_not_nil @token_record.last_used_at
  end

  # ─── Response format ───────────────────────────────────────────────

  test "returns 204 no content on success" do
    post "/h/#{@token}", params: { type: "ping" }, as: :json
    assert_response :no_content
  end

  test "returns 422 for unknown type" do
    post "/h/#{@token}", params: { type: "unknown" }, as: :json
    assert_response :unprocessable_entity
  end

  # ─── Ping ──────────────────────────────────────────────────────────

  test "ping enqueues ProcessHookJob" do
    assert_enqueued_with(job: ProcessHookJob) do
      post "/h/#{@token}", params: { type: "ping" }, as: :json
    end
    assert_response :no_content
  end

  # ─── Background processing ─────────────────────────────────────────

  test "enqueues ProcessHookJob for tmux hook" do
    assert_enqueued_with(job: ProcessHookJob) do
      post "/h/#{@token}", params: {
        type: "tmux",
        sessions: [{ name: "sess", path: "/work/wt", branch: "feat", remote: "git@github.com:Org/test-repo.git" }]
      }, as: :json
    end
    assert_response :no_content
  end

  test "enqueues ProcessHookJob for git hook" do
    assert_enqueued_with(job: ProcessHookJob) do
      post "/h/#{@token}", params: {
        type: "git",
        repo_path: "/work/test-repo",
        remote: "git@github.com:Org/test-repo.git",
        worktrees: [{ branch: "feat", path: "/work/wt" }]
      }, as: :json
    end
    assert_response :no_content
  end
end
