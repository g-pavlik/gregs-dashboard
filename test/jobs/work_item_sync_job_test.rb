require "test_helper"

class WorkItemSyncJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo")
    @item = @project.work_items.create!(
      branch_name: "123-fix-auth",
      title: "Fix Auth",
      gh_pr_number: 42,
      gh_pr_state: "open",
      gh_issue_number: 123,
      gh_issue_state: "open",
      priority_position: 1
    )
    @job = WorkItemSyncJob.new
    @main_branch_unstub = nil
  end

  teardown do
    @main_branch_unstub&.call
  end

  test "updates PR and issue state from GitHub" do
    pr_json = { "state" => "MERGED", "reviewDecision" => "APPROVED", "statusCheckRollup" => [] }.to_json
    issue_json = { "state" => "CLOSED" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)

    @job.perform(@item.id)

    @item.reload
    assert_equal "merged", @item.gh_pr_state
    assert_equal "approved", @item.gh_pr_review_decision
    assert_equal "closed", @item.gh_issue_state
    assert_not_nil @item.last_synced_at
  end

  test "gh pr view command does not include unsupported fields" do
    commands_run = []
    @job.define_singleton_method(:`) do |cmd|
      commands_run << cmd
      if cmd.include?("gh pr view")
        { "state" => "MERGED", "reviewDecision" => "APPROVED", "statusCheckRollup" => [] }.to_json
      elsif cmd.include?("gh issue view")
        { "state" => "CLOSED" }.to_json
      elsif cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      else
        ""
      end
    end

    @job.perform(@item.id)

    pr_view_cmd = commands_run.find { |c| c.include?("gh pr view") }
    assert_not_nil pr_view_cmd, "Expected gh pr view to be called"
    assert_not_includes pr_view_cmd, "reviewThreads", "reviewThreads is not supported by gh pr view"
  end

  test "updates unresolved review thread count via GraphQL" do
    graphql_response = {
      "data" => {
        "repository" => {
          "pullRequest" => {
            "reviewThreads" => { "nodes" => [
              { "isResolved" => false },
              { "isResolved" => true },
              { "isResolved" => false }
            ] }
          }
        }
      }
    }.to_json

    pr_json = { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json, graphql_json: graphql_response)

    @job.perform(@item.id)

    @item.reload
    assert_equal 2, @item.gh_pr_review_thread_count
  end

  test "updates checks state to success when all checks pass" do
    pr_json = {
      "state" => "OPEN",
      "reviewDecision" => nil,
      "reviewThreads" => [],
      "statusCheckRollup" => [
        { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" }
      ]
    }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)
    @job.perform(@item.id)

    @item.reload
    assert_equal "success", @item.gh_pr_checks_state
  end

  test "updates checks state to failure when any check fails" do
    pr_json = {
      "state" => "OPEN",
      "reviewDecision" => nil,
      "reviewThreads" => [],
      "statusCheckRollup" => [
        { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" },
        { "name" => "Lint", "status" => "COMPLETED", "conclusion" => "FAILURE" }
      ]
    }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)
    @job.perform(@item.id)

    @item.reload
    assert_equal "failure", @item.gh_pr_checks_state
  end

  test "updates checks state to pending when checks are running" do
    pr_json = {
      "state" => "OPEN",
      "reviewDecision" => nil,
      "reviewThreads" => [],
      "statusCheckRollup" => [
        { "name" => "CI", "status" => "IN_PROGRESS", "conclusion" => nil }
      ]
    }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)
    @job.perform(@item.id)

    @item.reload
    assert_equal "pending", @item.gh_pr_checks_state
  end

  test "skips archived items" do
    @item.update!(archived: true)

    @job.perform(@item.id)

    @item.reload
    assert_equal "open", @item.gh_pr_state
    assert_nil @item.last_synced_at
  end

  test "skips unranked items" do
    @item.update!(priority_position: nil)

    @job.perform(@item.id)

    @item.reload
    assert_equal "open", @item.gh_pr_state
    assert_nil @item.last_synced_at
  end

  test "skips recently synced items" do
    @item.update!(last_synced_at: 1.minute.ago)

    @job.perform(@item.id)

    @item.reload
    assert_equal "open", @item.gh_pr_state
  end

  test "handles missing work item gracefully" do
    assert_nothing_raised { @job.perform(-1) }
  end

  test "syncs only PR when no issue number" do
    @item.update!(gh_issue_number: nil, gh_issue_state: nil)

    pr_json = { "state" => "CLOSED", "reviewDecision" => nil }.to_json

    stub_gh_calls(pr_json: pr_json)

    @job.perform(@item.id)

    @item.reload
    assert_equal "closed", @item.gh_pr_state
    assert_nil @item.gh_pr_review_decision
    assert_not_nil @item.last_synced_at
  end

  test "syncs only issue when no PR number" do
    @item.update!(gh_pr_number: nil, gh_pr_state: nil)

    issue_json = { "state" => "CLOSED" }.to_json

    stub_gh_calls(issue_json: issue_json)

    @job.perform(@item.id)

    @item.reload
    assert_equal "closed", @item.gh_issue_state
    assert_not_nil @item.last_synced_at
  end

  test "re-enqueues with delay based on position" do
    pr_json = { "state" => "OPEN", "reviewDecision" => nil }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)

    assert_enqueued_with(job: WorkItemSyncJob, args: [@item.id]) do
      @job.perform(@item.id)
    end
  end

  test "discovers merged PR for branch-only item with no issue" do
    item = @project.work_items.create!(
      branch_name: "feature-branch",
      title: "Branch Only",
      gh_pr_number: nil,
      gh_pr_state: nil,
      gh_issue_number: nil,
      gh_issue_state: nil,
      priority_position: 1
    )

    pr_list_json = [{ "number" => 99, "state" => "MERGED" }].to_json
    stub_gh_calls(pr_list_json: pr_list_json)
    stub_main_branch("main")

    @job.perform(item.id)

    item.reload
    assert_equal 99, item.gh_pr_number
    assert_equal "merged", item.gh_pr_state
    assert_not_nil item.last_synced_at
  end

  test "does not discover PR when no merged PR exists" do
    item = @project.work_items.create!(
      branch_name: "feature-branch",
      title: "Branch Only",
      gh_pr_number: nil,
      gh_pr_state: nil,
      gh_issue_number: nil,
      gh_issue_state: nil,
      priority_position: 1
    )

    stub_gh_calls(pr_list_json: "[]")
    stub_main_branch("main")

    @job.perform(item.id)

    item.reload
    assert_nil item.gh_pr_number
    assert_nil item.gh_pr_state
    assert_not_nil item.last_synced_at
  end

  test "broadcasts refresh when PR state changes" do
    pr_json = { "state" => "MERGED", "reviewDecision" => "APPROVED" }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@item.id)

    assert_equal 1, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
  end

  test "broadcasts refresh when issue state changes" do
    pr_json = { "state" => "OPEN", "reviewDecision" => nil }.to_json
    issue_json = { "state" => "CLOSED" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@item.id)

    assert_equal 1, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
  end

  test "does not broadcast refresh when no fields change" do
    pr_json = { "state" => "OPEN", "reviewDecision" => nil }.to_json
    issue_json = { "state" => "OPEN" }.to_json

    stub_gh_calls(pr_json: pr_json, issue_json: issue_json)

    refresh_count = 0
    original = Turbo::StreamsChannel.method(:broadcast_refresh_to)
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to) do |*args, **kwargs|
      refresh_count += 1
    end

    @job.perform(@item.id)

    assert_equal 0, refresh_count
  ensure
    Turbo::StreamsChannel.define_singleton_method(:broadcast_refresh_to, original)
  end

  test "handles invalid JSON from gh gracefully" do
    stub_gh_calls(pr_json: "not json", issue_json: "also not json")

    assert_nothing_raised { @job.perform(@item.id) }

    @item.reload
    # Job still completes and marks as synced even if gh returned bad data
    assert_not_nil @item.last_synced_at
    # State unchanged since JSON parse failed
    assert_equal "open", @item.gh_pr_state
  end

  private

  def stub_main_branch(branch)
    original = Project.instance_method(:main_branch)
    Project.define_method(:main_branch) { branch }
    @main_branch_unstub = -> { Project.define_method(:main_branch, original) }
  end

  def stub_gh_calls(pr_json: nil, issue_json: nil, pr_list_json: nil, graphql_json: nil)
    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("gh api graphql")
        graphql_json || ""
      elsif cmd.include?("gh pr view")
        pr_json || ""
      elsif cmd.include?("gh pr list")
        pr_list_json || ""
      elsif cmd.include?("gh issue view")
        issue_json || ""
      elsif cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      else
        ""
      end
    end
  end
end
