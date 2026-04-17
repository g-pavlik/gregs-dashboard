require "net/http"
require "cgi"

class GitlabClient
  BULK_TTL = 2.minutes
  ITEM_TTL = 3.minutes
  API_URL = "https://gitlab.com/api/v4"

  def initialize(repo, token: nil, username: nil)
    @repo = repo
    @encoded_repo = CGI.escape(repo)
    @token = token
    @username = username
  end

  def pr_list_open
    return [] if @token.blank? || @username.blank?

    cached("pr_list_open", expires_in: BULK_TTL) do
      path = "/projects/#{@encoded_repo}/merge_requests?state=opened&author_username=#{CGI.escape(@username)}&per_page=100"
      mrs = rest_get(path) || []
      mrs.map { |mr| normalize_mr(mr) }
    end
  end

  def pr_list_merged(limit: 10)
    return [] if @token.blank? || @username.blank?

    cached("pr_list_merged:#{limit}", expires_in: BULK_TTL) do
      path = "/projects/#{@encoded_repo}/merge_requests?state=merged&author_username=#{CGI.escape(@username)}&order_by=updated_at&sort=desc&per_page=#{limit}"
      mrs = rest_get(path) || []
      mrs.map { |mr| normalize_mr(mr, skip_pipelines: true) }
    end
  end

  def pr_view(iid)
    return nil if @token.blank?

    cached("pr_view:#{iid}", expires_in: ITEM_TTL) do
      mr = rest_get("/projects/#{@encoded_repo}/merge_requests/#{iid}")
      return nil if mr.nil?
      normalize_mr(mr).slice("state", "reviewDecision", "statusCheckRollup")
    end
  end

  def pr_list_by_branch(branch, state: "all", base: nil)
    return [] if @token.blank?

    cached("pr_list_by_branch:#{branch}:#{state}:#{base}", expires_in: ITEM_TTL) do
      params = ["source_branch=#{CGI.escape(branch)}", "per_page=1"]
      gl_state = case state
                 when "open" then "opened"
                 when "all" then nil
                 else state
                 end
      params << "state=#{gl_state}" if gl_state
      params << "target_branch=#{CGI.escape(base)}" if base
      mrs = rest_get("/projects/#{@encoded_repo}/merge_requests?#{params.join('&')}") || []
      mrs.map { |mr| normalize_mr(mr, skip_pipelines: true) }
    end
  end

  def issue_list_open
    return [] if @token.blank? || @username.blank?

    cached("issue_list_open", expires_in: BULK_TTL) do
      path = "/projects/#{@encoded_repo}/issues?state=opened&assignee_username=#{CGI.escape(@username)}&per_page=100"
      issues = rest_get(path) || []
      issues.map do |i|
        { "number" => i["iid"], "title" => i["title"], "state" => i["state"] == "opened" ? "OPEN" : "CLOSED" }
      end
    end
  end

  def issue_view(iid)
    return nil if @token.blank?

    cached("issue_view:#{iid}", expires_in: ITEM_TTL) do
      issue = rest_get("/projects/#{@encoded_repo}/issues/#{iid}")
      return nil if issue.nil?
      { "number" => issue["iid"], "state" => issue["state"] == "opened" ? "OPEN" : "CLOSED" }
    end
  end

  def review_threads(mr_iid)
    return 0 if @token.blank?

    cached("review_threads:#{mr_iid}", expires_in: ITEM_TTL) do
      discussions = rest_get("/projects/#{@encoded_repo}/merge_requests/#{mr_iid}/discussions?per_page=100") || []
      count_unresolved(discussions)
    end
  end

  def review_threads_batch(mr_iids)
    return {} if mr_iids.empty? || @token.blank?

    mr_iids.each_with_object({}) do |iid, result|
      result[iid] = review_threads(iid)
    end
  end

  def self.rate_limit
    Rails.cache.read("gl:rate_limit")
  end

  private

  def rest_get(path)
    uri = URI("#{API_URL}#{path}")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{@token}"

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) { |http| http.request(req) }
    return nil unless response.is_a?(Net::HTTPSuccess)
    JSON.parse(response.body)
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError
    nil
  end

  def normalize_mr(mr, skip_pipelines: false)
    iid = mr["iid"]
    state = case mr["state"]
            when "opened"  then "OPEN"
            when "merged"  then "MERGED"
            when "closed"  then "CLOSED"
            else mr["state"]&.upcase
            end

    checks = skip_pipelines ? [] : fetch_pipeline_checks(iid)
    review_decision = fetch_review_decision(iid) unless skip_pipelines

    {
      "number" => iid,
      "title" => mr["title"],
      "state" => state,
      "reviewDecision" => review_decision,
      "baseRefName" => mr["target_branch"],
      "headRefName" => mr["source_branch"],
      "closingIssuesReferences" => [],
      "statusCheckRollup" => checks
    }
  end

  def fetch_pipeline_checks(mr_iid)
    pipelines = rest_get("/projects/#{@encoded_repo}/merge_requests/#{mr_iid}/pipelines?per_page=1") || []
    latest = pipelines.first
    return [] if latest.nil?

    status = latest["status"]
    completed = %w[success failed canceled skipped manual].include?(status)
    conclusion = case status
                 when "success" then "success"
                 when "failed", "canceled" then "failure"
                 end

    [{ "name" => "pipeline", "status" => completed ? "COMPLETED" : "PENDING", "conclusion" => conclusion }]
  end

  def fetch_review_decision(mr_iid)
    approvals = rest_get("/projects/#{@encoded_repo}/merge_requests/#{mr_iid}/approvals")
    return nil if approvals.nil?
    approvals["approved"] ? "APPROVED" : nil
  end

  def count_unresolved(discussions)
    discussions.sum do |discussion|
      notes = discussion["notes"] || []
      resolvable = notes.any? { |n| n["resolvable"] }
      unresolved = notes.any? { |n| n["resolvable"] && !n["resolved"] }
      (resolvable && unresolved) ? 1 : 0
    end
  end

  def cached(suffix, expires_in:, &block)
    Rails.cache.fetch("gl:#{@repo}:#{suffix}", expires_in: expires_in, &block)
  end
end
