require "test_helper"

class WorkItemSyncJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include WorkItemTestHelper

  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo")
    @item = create_work_item_with_branch(
      project: @project, branch_name: "123-fix-auth", title: "Fix Auth",
      gh_pr_number: 42, gh_pr_state: "open",
      gh_issue_number: 123, gh_issue_state: "open",
      priority_position: 1
    )
    @job = WorkItemSyncJob.new
    stub_github_repo("Org/repo")
  end

  teardown do
    unstub_github_repo
    unstub_main_branch
    unstub_github_client
  end

  test "updates PR and issue state from GitHub" do
    stub_client(
      pr_view: { "state" => "MERGED", "reviewDecision" => "APPROVED", "statusCheckRollup" => [] },
      issue_view: { "state" => "CLOSED" },
      review_threads: 0
    )

    @job.perform(@item.id)

    branch = @item.branches.first.reload
    assert_equal "merged", branch.gh_pr_state
    assert_equal "approved", branch.gh_pr_review_decision
    assert_equal "closed", @item.reload.gh_issue_state
    assert_not_nil branch.last_synced_at
  end

  test "updates unresolved review thread count" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] },
      issue_view: { "state" => "OPEN" },
      review_threads: 3
    )

    @job.perform(@item.id)

    assert_equal 3, @item.branches.first.reload.gh_pr_review_thread_count
  end

  test "skips archived items" do
    @item.update!(archived: true)

    @job.perform(@item.id)

    branch = @item.branches.first.reload
    assert_equal "open", branch.gh_pr_state
    assert_nil branch.last_synced_at
  end

  test "syncs unranked items with default interval" do
    @item.update!(priority_position: nil)

    stub_client(
      pr_view: { "state" => "MERGED", "reviewDecision" => "APPROVED", "statusCheckRollup" => [] },
      issue_view: { "state" => "CLOSED" },
      review_threads: 0
    )

    @job.perform(@item.id)

    assert_equal "merged", @item.branches.first.reload.gh_pr_state
    assert_not_nil @item.branches.first.last_synced_at
  end

  test "skips recently synced branches" do
    @item.branches.first.update!(last_synced_at: 1.minute.ago)

    @job.perform(@item.id)

    assert_equal "open", @item.branches.first.reload.gh_pr_state
  end

  test "handles missing work item gracefully" do
    assert_nothing_raised { @job.perform(-1) }
  end

  test "syncs only PR when no issue number" do
    @item.update!(gh_issue_number: nil, gh_issue_state: nil)

    stub_client(
      pr_view: { "state" => "CLOSED", "reviewDecision" => nil, "statusCheckRollup" => [] },
      review_threads: 0
    )

    @job.perform(@item.id)

    branch = @item.branches.first.reload
    assert_equal "closed", branch.gh_pr_state
    assert_nil branch.gh_pr_review_decision
    assert_not_nil branch.last_synced_at
  end

  test "syncs only issue when no PR number" do
    @item.branches.first.update!(gh_pr_number: nil, gh_pr_state: nil)

    stub_client(issue_view: { "state" => "CLOSED" })

    @job.perform(@item.id)

    assert_equal "closed", @item.reload.gh_issue_state
  end

  test "re-enqueues with delay based on position" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )

    assert_enqueued_with(job: WorkItemSyncJob, args: [@item.id]) do
      @job.perform(@item.id)
    end
  end

  test "discovers merged PR for branch-only item with no issue" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feature-branch", title: "Branch Only",
      priority_position: 1
    )

    stub_client(
      pr_list_by_branch: [{ "number" => 99, "state" => "MERGED" }]
    )
    stub_main_branch("main")

    @job.perform(item.id)

    branch = item.branches.first.reload
    assert_equal 99, branch.gh_pr_number
    assert_equal "merged", branch.gh_pr_state
    assert_not_nil branch.last_synced_at
  end

  test "does not discover PR when no merged PR exists" do
    item = create_work_item_with_branch(
      project: @project, branch_name: "feature-branch", title: "Branch Only",
      priority_position: 1
    )

    stub_client(pr_list_by_branch: [])
    stub_main_branch("main")

    @job.perform(item.id)

    branch = item.branches.first.reload
    assert_nil branch.gh_pr_number
    assert_not_nil branch.last_synced_at
  end

  test "broadcasts refresh when PR state changes" do
    stub_client(
      pr_view: { "state" => "MERGED", "reviewDecision" => "APPROVED", "statusCheckRollup" => [] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )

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
    @item.branches.first.update!(gh_pr_review_thread_count: 0)

    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )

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

  test "updates checks state to success when all checks pass" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [
        { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" }
      ] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )
    @job.perform(@item.id)
    assert_equal "success", @item.branches.first.reload.gh_pr_checks_state
  end

  test "updates checks state to failure when any check fails" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [
        { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" },
        { "name" => "Lint", "status" => "COMPLETED", "conclusion" => "FAILURE" }
      ] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )
    @job.perform(@item.id)
    branch = @item.branches.first.reload
    assert_equal "failure", branch.gh_pr_checks_state
    assert_equal "Lint", branch.gh_pr_checks_failed
  end

  test "deduplicates checks by name keeping latest entry" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [
        { "name" => "check-boxes", "status" => "COMPLETED", "conclusion" => "FAILURE" },
        { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" },
        { "name" => "check-boxes", "status" => "COMPLETED", "conclusion" => "SUCCESS" }
      ] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )
    @job.perform(@item.id)
    branch = @item.branches.first.reload
    assert_equal "success", branch.gh_pr_checks_state
    assert_nil branch.gh_pr_checks_failed
  end

  test "updates checks state to pending when checks are running" do
    stub_client(
      pr_view: { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [
        { "name" => "CI", "status" => "IN_PROGRESS", "conclusion" => nil }
      ] },
      issue_view: { "state" => "OPEN" },
      review_threads: 0
    )
    @job.perform(@item.id)
    assert_equal "pending", @item.branches.first.reload.gh_pr_checks_state
  end

  test "gh pr view command does not include unsupported fields" do
    commands_run = []
    client = GithubClient.new("Org/repo")

    client.define_singleton_method(:run) do |cmd|
      commands_run << cmd
      if cmd.include?("gh pr view")
        { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] }.to_json
      elsif cmd.include?("gh issue view")
        { "state" => "OPEN" }.to_json
      elsif cmd.include?("gh api graphql")
        { "data" => { "repository" => { "pullRequest" => { "reviewThreads" => { "nodes" => [] } } } } }.to_json
      else
        ""
      end
    end

    GithubClient.define_singleton_method(:new) { |_| client }

    @job.perform(@item.id)

    pr_view_cmd = commands_run.find { |c| c.include?("gh pr view") }
    assert_not_nil pr_view_cmd, "Expected gh pr view to be called"
    assert_not_includes pr_view_cmd, "reviewThreads", "reviewThreads is not supported by gh pr view"
  ensure
    unstub_github_client
  end

  private

  def stub_github_repo(repo)
    @original_github_repo ||= Project.instance_method(:github_repo)
    Project.define_method(:github_repo) { repo }
  end

  def unstub_github_repo
    Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
  end

  def stub_main_branch(branch)
    @original_main_branch ||= Project.instance_method(:main_branch)
    Project.define_method(:main_branch) { branch }
  end

  def unstub_main_branch
    Project.define_method(:main_branch, @original_main_branch) if @original_main_branch
  end

  def unstub_github_client
    GithubClient.singleton_class.remove_method(:new) if GithubClient.singleton_class.method_defined?(:new, false)
  end

  def stub_client(pr_view: nil, issue_view: nil, review_threads: nil, pr_list_by_branch: [])
    client = GithubClient.new("Org/repo")
    client.define_singleton_method(:pr_view) { |_| pr_view }
    client.define_singleton_method(:issue_view) { |_| issue_view }
    client.define_singleton_method(:review_threads) { |_| review_threads }
    client.define_singleton_method(:pr_list_by_branch) { |*_| pr_list_by_branch }

    GithubClient.define_singleton_method(:new) { |_| client }
  end
end
