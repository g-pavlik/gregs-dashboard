class GithubClient
  BULK_TTL = 2.minutes
  ITEM_TTL = 3.minutes

  def initialize(repo)
    @repo = repo
    @escaped_repo = Shellwords.escape(repo)
  end

  def pr_list_open
    cached("pr_list_open", expires_in: BULK_TTL) do
      json = run("gh pr list --author @me --state open --limit 100 --json number,title,state,reviewDecision,baseRefName,headRefName,closingIssuesReferences,statusCheckRollup --repo #{@escaped_repo}")
      parse_array(json)
    end
  end

  def pr_list_merged(limit: 10)
    cached("pr_list_merged:#{limit}", expires_in: BULK_TTL) do
      json = run("gh pr list --author @me --state merged --limit #{limit} --json number,title,state,reviewDecision,baseRefName,headRefName,closingIssuesReferences --repo #{@escaped_repo}")
      parse_array(json)
    end
  end

  def pr_view(number)
    cached("pr_view:#{number}", expires_in: ITEM_TTL) do
      json = run("gh pr view #{number} --json state,reviewDecision,statusCheckRollup --repo #{@escaped_repo}")
      parse_object(json)
    end
  end

  def pr_list_by_branch(branch, state: "all", base: nil)
    cached("pr_list_by_branch:#{branch}:#{state}:#{base}", expires_in: ITEM_TTL) do
      cmd = "gh pr list --head #{Shellwords.escape(branch)} --state #{state} --limit 1 --json number,state,reviewDecision,baseRefName,closingIssuesReferences --repo #{@escaped_repo}"
      cmd += " --base #{Shellwords.escape(base)}" if base
      json = run(cmd)
      parse_array(json)
    end
  end

  def issue_list_open
    cached("issue_list_open", expires_in: BULK_TTL) do
      json = run("gh issue list --assignee @me --state open --limit 100 --json number,title,state --repo #{@escaped_repo}")
      parse_array(json)
    end
  end

  def issue_view(number)
    cached("issue_view:#{number}", expires_in: ITEM_TTL) do
      json = run("gh issue view #{number} --json number,state --repo #{@escaped_repo}")
      parse_object(json)
    end
  end

  def review_threads(pr_number)
    cached("review_threads:#{pr_number}", expires_in: ITEM_TTL) do
      owner, name = @repo.split("/", 2)
      query = "{ rateLimit { limit remaining resetAt } repository(owner: \"#{owner}\", name: \"#{name}\") { pullRequest(number: #{pr_number}) { reviewThreads(first: 100) { nodes { isResolved } } } } }"
      json = run("gh api graphql -f query=#{Shellwords.escape(query)}")
      data = parse_object(json)
      stash_rate_limit(data)
      threads = data&.dig("data", "repository", "pullRequest", "reviewThreads", "nodes") || []
      threads.count { |t| !t["isResolved"] }
    end
  end

  def review_threads_batch(pr_numbers)
    return {} if pr_numbers.empty?

    cached("review_threads_batch:#{pr_numbers.sort.join(',')}", expires_in: BULK_TTL) do
      owner, name = @repo.split("/", 2)
      aliases = pr_numbers.map { |n| "pr#{n}: pullRequest(number: #{n}) { number reviewThreads(first: 100) { nodes { isResolved } } }" }
      query = "{ rateLimit { limit remaining resetAt } repository(owner: \"#{owner}\", name: \"#{name}\") { #{aliases.join(" ")} } }"
      json = run("gh api graphql -f query=#{Shellwords.escape(query)}")
      data = parse_object(json)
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

  def run(cmd)
    `#{cmd} 2>/dev/null`
  end

  def parse_array(json)
    return [] if json.blank?
    JSON.parse(json)
  rescue JSON::ParserError
    []
  end

  def parse_object(json)
    return nil if json.blank?
    JSON.parse(json)
  rescue JSON::ParserError
    nil
  end
end
