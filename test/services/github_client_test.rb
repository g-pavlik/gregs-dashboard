require "test_helper"

class GithubClientTest < ActiveSupport::TestCase
  setup do
    Rails.cache.clear
    @client = GithubClient.new("TestOwner/test-repo", token: "fake-token", username: "testuser")
  end

  # ─── Token required ────────────────────────────────────────────────

  test "returns empty results when token is blank" do
    client = GithubClient.new("O/R", token: nil, username: "u")
    assert_equal [], client.pr_list_open
    assert_equal [], client.pr_list_merged
    assert_nil client.pr_view(1)
    assert_equal [], client.pr_list_by_branch("feat")
    assert_equal [], client.issue_list_open
    assert_nil client.issue_view(1)
    assert_equal 0, client.review_threads(1)
    assert_equal({}, client.review_threads_batch([1]))
  end

  # ─── GraphQL methods ───────────────────────────────────────────────

  test "pr_list_open normalizes GraphQL response" do
    stub_graphql({
      "data" => {
        "rateLimit" => { "limit" => 5000, "remaining" => 4999, "resetAt" => "2026-04-11T12:00:00Z" },
        "search" => { "nodes" => [{
          "number" => 42, "title" => "Add feature", "state" => "OPEN",
          "reviewDecision" => "APPROVED", "baseRefName" => "main", "headRefName" => "feat",
          "closingIssuesReferences" => { "nodes" => [{ "number" => 10, "state" => "OPEN" }] },
          "commits" => { "nodes" => [{ "commit" => { "statusCheckRollup" => { "contexts" => { "nodes" => [
            { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" }
          ] } } } }] }
        }] }
      }
    })

    prs = @client.pr_list_open
    assert_equal 1, prs.size
    pr = prs.first
    assert_equal 42, pr["number"]
    assert_equal "OPEN", pr["state"]
    assert_equal "feat", pr["headRefName"]
    assert_equal "main", pr["baseRefName"]
    assert_equal "APPROVED", pr["reviewDecision"]
    assert_equal 1, pr["statusCheckRollup"].size
    assert_equal 1, pr["closingIssuesReferences"].size
  end

  test "pr_view normalizes single PR response" do
    stub_graphql({
      "data" => {
        "rateLimit" => { "limit" => 5000, "remaining" => 4998, "resetAt" => "2026-04-11T12:00:00Z" },
        "repository" => { "pullRequest" => {
          "state" => "OPEN", "reviewDecision" => "REVIEW_REQUIRED",
          "commits" => { "nodes" => [{ "commit" => { "statusCheckRollup" => { "contexts" => { "nodes" => [] } } } }] }
        } }
      }
    })

    pr = @client.pr_view(42)
    assert_not_nil pr
    assert_equal "OPEN", pr["state"]
    assert_equal "REVIEW_REQUIRED", pr["reviewDecision"]
    assert_equal [], pr["statusCheckRollup"]
  end

  test "pr_view returns nil when PR not found" do
    stub_graphql({ "data" => { "rateLimit" => { "limit" => 5000, "remaining" => 4998, "resetAt" => "x" }, "repository" => { "pullRequest" => nil } } })
    assert_nil @client.pr_view(99999)
  end

  test "review_threads returns unresolved count" do
    stub_graphql({
      "data" => {
        "rateLimit" => { "limit" => 5000, "remaining" => 4800, "resetAt" => "2026-04-11T12:00:00Z" },
        "repository" => { "pullRequest" => { "reviewThreads" => { "nodes" => [
          { "isResolved" => false }, { "isResolved" => true }, { "isResolved" => true }
        ] } } }
      }
    })

    assert_equal 1, @client.review_threads(7686)
  end

  test "review_threads_batch returns counts keyed by PR number" do
    stub_graphql({
      "data" => {
        "rateLimit" => { "limit" => 5000, "remaining" => 4750, "resetAt" => "2026-04-11T12:00:00Z" },
        "repository" => {
          "pr7686" => { "number" => 7686, "reviewThreads" => { "nodes" => [{ "isResolved" => false }] } },
          "pr7889" => { "number" => 7889, "reviewThreads" => { "nodes" => [{ "isResolved" => true }] } }
        }
      }
    })

    counts = @client.review_threads_batch([7686, 7889])
    assert_equal 1, counts[7686]
    assert_equal 0, counts[7889]
  end

  # ─── REST methods ──────────────────────────────────────────────────

  test "pr_list_by_branch normalizes REST response" do
    stub_rest([{
      "number" => 7776, "state" => "open",
      "head" => { "ref" => "feat" }, "base" => { "ref" => "main" }
    }])

    prs = @client.pr_list_by_branch("feat")
    assert_equal 1, prs.size
    assert_equal 7776, prs.first["number"]
    assert_equal "OPEN", prs.first["state"]
  end

  test "issue_list_open filters out pull requests" do
    stub_rest([
      { "number" => 1, "title" => "Bug", "state" => "open" },
      { "number" => 2, "title" => "PR", "state" => "open", "pull_request" => {} }
    ])

    issues = @client.issue_list_open
    assert_equal 1, issues.size
    assert_equal "Bug", issues.first["title"]
  end

  test "issue_view returns normalized issue" do
    stub_rest({ "number" => 99, "state" => "closed" })

    issue = @client.issue_view(99)
    assert_equal 99, issue["number"]
    assert_equal "CLOSED", issue["state"]
  end

  # ─── Caching ───────────────────────────────────────────────────────

  test "caches responses and avoids duplicate API calls" do
    Rails.cache.clear
    call_count = 0
    @client.define_singleton_method(:graphql) do |query|
      call_count += 1
      { "data" => { "rateLimit" => { "limit" => 5000, "remaining" => 4999, "resetAt" => "x" }, "repository" => { "pullRequest" => { "state" => "OPEN", "reviewDecision" => nil, "commits" => { "nodes" => [] } } } } }
    end

    @client.pr_view(7686)
    @client.pr_view(7686)
    assert_equal 1, call_count
  end

  # ─── Rate limit ────────────────────────────────────────────────────

  test "stashes rate limit from GraphQL responses" do
    Rails.cache.clear
    stub_graphql({
      "data" => {
        "rateLimit" => { "limit" => 5000, "remaining" => 4800, "resetAt" => "2026-04-11T12:00:00Z" },
        "repository" => { "pullRequest" => { "reviewThreads" => { "nodes" => [] } } }
      }
    })

    @client.review_threads(1)
    rl = GithubClient.rate_limit
    assert_equal 5000, rl["limit"]
    assert_equal 4800, rl["remaining"]
  end

  test "rate_limit returns nil when no data cached" do
    Rails.cache.clear
    assert_nil GithubClient.rate_limit
  end

  # ─── Error handling ────────────────────────────────────────────────

  test "handles nil GraphQL response gracefully" do
    Rails.cache.clear
    stub_graphql(nil)
    assert_equal [], @client.pr_list_open
  end

  private

  def stub_graphql(response)
    @client.define_singleton_method(:graphql) { |_query| response }
  end

  def stub_rest(response)
    @client.define_singleton_method(:rest_get) { |_path| response }
  end
end
