require "net/http"

class GithubClient
  BULK_TTL = 2.minutes
  ITEM_TTL = 3.minutes
  API_URL = "https://api.github.com"

  def initialize(repo, token: nil, username: nil)
    @repo = repo
    @owner, @name = repo.split("/", 2)
    @token = token
    @username = username
  end

  def pr_list_open
    return [] if @token.blank?

    cached("pr_list_open", expires_in: BULK_TTL) do
      query = <<~GQL
        {
          rateLimit { limit remaining resetAt }
          search(query: "repo:#{@repo} is:pr is:open author:#{@username}", type: ISSUE, first: 100) {
            nodes {
              ... on PullRequest {
                number title state reviewDecision baseRefName headRefName
                closingIssuesReferences(first: 10) { nodes { number state } }
                commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
                  ... on CheckRun { name status conclusion }
                  ... on StatusContext { context state }
                } } } } } }
              }
            }
          }
        }
      GQL
      data = graphql(query)
      stash_rate_limit(data)
      nodes = data&.dig("data", "search", "nodes") || []
      nodes.map { |pr| normalize_pr(pr) }
    end
  end

  def pr_list_merged(limit: 10)
    return [] if @token.blank?

    cached("pr_list_merged:#{limit}", expires_in: BULK_TTL) do
      query = <<~GQL
        {
          rateLimit { limit remaining resetAt }
          search(query: "repo:#{@repo} is:pr is:merged author:#{@username} sort:updated-desc", type: ISSUE, first: #{limit}) {
            nodes {
              ... on PullRequest {
                number title state reviewDecision baseRefName headRefName
                closingIssuesReferences(first: 10) { nodes { number state } }
              }
            }
          }
        }
      GQL
      data = graphql(query)
      stash_rate_limit(data)
      nodes = data&.dig("data", "search", "nodes") || []
      nodes.map { |pr| normalize_pr(pr) }
    end
  end

  def pr_view(number)
    return nil if @token.blank?

    cached("pr_view:#{number}", expires_in: ITEM_TTL) do
      query = <<~GQL
        {
          rateLimit { limit remaining resetAt }
          repository(owner: "#{@owner}", name: "#{@name}") {
            pullRequest(number: #{number}) {
              state reviewDecision
              commits(last: 1) { nodes { commit { statusCheckRollup { contexts(first: 100) { nodes {
                ... on CheckRun { name status conclusion }
                ... on StatusContext { context state }
              } } } } } }
            }
          }
        }
      GQL
      data = graphql(query)
      stash_rate_limit(data)
      pr = data&.dig("data", "repository", "pullRequest")
      pr ? normalize_pr_view(pr) : nil
    end
  end

  def pr_list_by_branch(branch, state: "all", base: nil)
    return [] if @token.blank?

    cached("pr_list_by_branch:#{branch}:#{state}:#{base}", expires_in: ITEM_TTL) do
      path = "/repos/#{@repo}/pulls?head=#{@owner}:#{branch}&state=#{state}&per_page=1"
      path += "&base=#{base}" if base
      prs = rest_get(path) || []
      prs.map { |pr| normalize_rest_pr(pr) }
    end
  end

  def issue_list_open
    return [] if @token.blank?

    cached("issue_list_open", expires_in: BULK_TTL) do
      path = "/repos/#{@repo}/issues?assignee=#{@username}&state=open&per_page=100"
      issues = rest_get(path) || []
      # REST /issues also returns PRs — filter them out
      issues.reject { |i| i.key?("pull_request") }.map do |issue|
        { "number" => issue["number"], "title" => issue["title"], "state" => issue["state"]&.upcase }
      end
    end
  end

  def issue_view(number)
    return nil if @token.blank?

    cached("issue_view:#{number}", expires_in: ITEM_TTL) do
      issue = rest_get("/repos/#{@repo}/issues/#{number}")
      return nil if issue.nil?
      { "number" => issue["number"], "state" => issue["state"]&.upcase }
    end
  end

  def review_threads(pr_number)
    return 0 if @token.blank?

    cached("review_threads:#{pr_number}", expires_in: ITEM_TTL) do
      query = "{ rateLimit { limit remaining resetAt } repository(owner: \"#{@owner}\", name: \"#{@name}\") { pullRequest(number: #{pr_number}) { reviewThreads(first: 100) { nodes { isResolved } } } } }"
      data = graphql(query)
      stash_rate_limit(data)
      threads = data&.dig("data", "repository", "pullRequest", "reviewThreads", "nodes") || []
      threads.count { |t| !t["isResolved"] }
    end
  end

  def review_threads_batch(pr_numbers)
    return {} if pr_numbers.empty? || @token.blank?

    cached("review_threads_batch:#{pr_numbers.sort.join(',')}", expires_in: BULK_TTL) do
      aliases = pr_numbers.map { |n| "pr#{n}: pullRequest(number: #{n}) { number reviewThreads(first: 100) { nodes { isResolved } } }" }
      query = "{ rateLimit { limit remaining resetAt } repository(owner: \"#{@owner}\", name: \"#{@name}\") { #{aliases.join(" ")} } }"
      data = graphql(query)
      stash_rate_limit(data)
      repo_data = data&.dig("data", "repository") || {}

      pr_numbers.each_with_object({}) do |n, result|
        pr_data = repo_data["pr#{n}"]
        next if pr_data.blank?
        threads = pr_data.dig("reviewThreads", "nodes") || []
        result[n] = threads.count { |t| !t["isResolved"] }
      end
    end
  end

  def self.rate_limit
    Rails.cache.read("gh:rate_limit")
  end

  private

  def graphql(query)
    uri = URI("#{API_URL}/graphql")
    req = Net::HTTP::Post.new(uri)
    req["Authorization"] = "Bearer #{@token}"
    req["Content-Type"] = "application/json"
    req.body = { query: query }.to_json

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) { |http| http.request(req) }
    return nil unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError
    nil
  end

  def rest_get(path)
    uri = URI("#{API_URL}#{path}")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@token}"
    req["Accept"] = "application/vnd.github+json"

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) { |http| http.request(req) }
    return nil unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError
    nil
  end

  # Normalize GraphQL PR (from search) to match existing format
  def normalize_pr(pr)
    checks = pr.dig("commits", "nodes", 0, "commit", "statusCheckRollup", "contexts", "nodes") || []
    {
      "number" => pr["number"],
      "title" => pr["title"],
      "state" => pr["state"],
      "reviewDecision" => pr["reviewDecision"],
      "baseRefName" => pr["baseRefName"],
      "headRefName" => pr["headRefName"],
      "closingIssuesReferences" => pr.dig("closingIssuesReferences", "nodes") || [],
      "statusCheckRollup" => checks.map { |c| normalize_check(c) }
    }
  end

  # Normalize GraphQL PR view (single PR lookup)
  def normalize_pr_view(pr)
    checks = pr.dig("commits", "nodes", 0, "commit", "statusCheckRollup", "contexts", "nodes") || []
    {
      "state" => pr["state"],
      "reviewDecision" => pr["reviewDecision"],
      "statusCheckRollup" => checks.map { |c| normalize_check(c) }
    }
  end

  # Normalize REST PR to match existing format
  def normalize_rest_pr(pr)
    {
      "number" => pr["number"],
      "state" => pr["state"]&.upcase,
      "reviewDecision" => nil,
      "baseRefName" => pr.dig("base", "ref"),
      "headRefName" => pr.dig("head", "ref"),
      "closingIssuesReferences" => []
    }
  end

  def normalize_check(check)
    if check.key?("name")
      { "name" => check["name"], "status" => check["status"], "conclusion" => check["conclusion"] }
    else
      { "name" => check["context"], "status" => check["state"] == "SUCCESS" ? "COMPLETED" : "PENDING", "conclusion" => check["state"]&.downcase }
    end
  end

  def stash_rate_limit(data)
    rl = data&.dig("data", "rateLimit")
    return unless rl

    previous = Rails.cache.read("gh:rate_limit")
    Rails.cache.write("gh:rate_limit", rl)

    if previous.nil? || previous["remaining"] != rl["remaining"]
      Turbo::StreamsChannel.broadcast_refresh_to("gh_rate_limit")
    end
  end

  def cached(suffix, expires_in:, &block)
    Rails.cache.fetch("gh:#{@repo}:#{suffix}", expires_in: expires_in, &block)
  end
end
