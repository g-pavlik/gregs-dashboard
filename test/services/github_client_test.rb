require "test_helper"

class GithubClientTest < ActiveSupport::TestCase
  setup do
    @client = GithubClient.new("Filial-Health/rails-core")
  end

  test "pr_list_open parses PR list response" do
    stub_run("gh pr list", fixture("gh/pr_list_open.json"))

    prs = @client.pr_list_open
    assert_kind_of Array, prs
    assert prs.any?

    pr = prs.first
    assert pr["number"].is_a?(Integer)
    assert_includes %w[OPEN CLOSED MERGED], pr["state"]
    assert pr.key?("headRefName")
    assert pr.key?("baseRefName")
    assert pr.key?("reviewDecision")
    assert pr.key?("statusCheckRollup")
  end

  test "pr_view parses single PR response" do
    stub_run("gh pr view 7686", fixture("gh/pr_view_7686.json"))

    pr = @client.pr_view(7686)
    assert_not_nil pr
    assert_includes %w[OPEN CLOSED MERGED], pr["state"]
    assert pr.key?("reviewDecision")
    assert pr.key?("statusCheckRollup")
  end

  test "pr_view returns nil for empty response" do
    stub_run("gh pr view 99999", "")

    assert_nil @client.pr_view(99999)
  end

  test "pr_list_by_branch finds PR by head branch" do
    stub_run("gh pr list --head 7548-migrate-gray-1to1", fixture("gh/pr_list_by_branch.json"))

    prs = @client.pr_list_by_branch("7548-migrate-gray-1to1")
    assert_equal 1, prs.length
    assert_equal 7776, prs.first["number"]
    assert_equal "OPEN", prs.first["state"]
  end

  test "issue_list_open parses issue list response" do
    stub_run("gh issue list", fixture("gh/issue_list_open.json"))

    issues = @client.issue_list_open
    assert_kind_of Array, issues
    assert issues.any?

    issue = issues.first
    assert issue["number"].is_a?(Integer)
    assert_includes %w[OPEN CLOSED], issue["state"]
    assert issue.key?("title")
  end

  test "review_threads returns unresolved count for single PR" do
    stub_run("gh api graphql", fixture("gh/graphql_review_threads_7686.json"))

    count = @client.review_threads(7686)
    assert_equal 1, count
  end

  test "review_threads_batch returns counts keyed by PR number" do
    stub_run("gh api graphql", fixture("gh/graphql_review_threads_batch.json"))

    counts = @client.review_threads_batch([7686, 7889])
    assert_equal 1, counts[7686]
    assert_equal 0, counts[7889]
  end

  test "review_threads_batch returns empty hash for empty input" do
    counts = @client.review_threads_batch([])
    assert_equal({}, counts)
  end

  test "caches responses and avoids duplicate API calls" do
    Rails.cache.clear
    call_count = 0
    @client.define_singleton_method(:run) do |cmd|
      call_count += 1
      { "state" => "OPEN", "reviewDecision" => nil, "statusCheckRollup" => [] }.to_json
    end

    @client.pr_view(7686)
    @client.pr_view(7686)

    assert_equal 1, call_count
  end

  test "different arguments produce separate cache entries" do
    Rails.cache.clear
    call_count = 0
    @client.define_singleton_method(:run) do |cmd|
      call_count += 1
      { "state" => "OPEN" }.to_json
    end

    @client.pr_view(100)
    @client.pr_view(200)

    assert_equal 2, call_count
  end

  test "handles invalid JSON gracefully" do
    stub_run("gh pr list", "not valid json")

    assert_equal [], @client.pr_list_open
  end

  test "handles command failure gracefully" do
    stub_run("gh pr view 123", "")

    assert_nil @client.pr_view(123)
  end

  test "review_threads stashes rate limit in cache" do
    Rails.cache.clear
    stub_run("gh api graphql", fixture("gh/graphql_review_threads_7686.json"))

    @client.review_threads(7686)

    rl = GithubClient.rate_limit
    assert_not_nil rl
    assert_equal 5000, rl["limit"]
    assert_equal 4800, rl["remaining"]
  end

  test "review_threads_batch stashes rate limit in cache" do
    Rails.cache.clear
    stub_run("gh api graphql", fixture("gh/graphql_review_threads_batch.json"))

    @client.review_threads_batch([7686, 7889])

    rl = GithubClient.rate_limit
    assert_not_nil rl
    assert_equal 5000, rl["limit"]
    assert_equal 4750, rl["remaining"]
  end

  test "rate_limit returns nil when no data cached" do
    Rails.cache.clear
    assert_nil GithubClient.rate_limit
  end

  private

  def fixture(path)
    File.read(Rails.root.join("test/fixtures", path))
  end

  def stub_run(match, output)
    @client.define_singleton_method(:run) do |cmd|
      cmd.include?(match) ? output : ""
    end
  end
end
