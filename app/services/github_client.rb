class GithubClient
  def initialize(repo)
    @repo = repo
    @escaped_repo = Shellwords.escape(repo)
  end

  def pr_list_open
    json = run("gh pr list --author @me --state open --limit 100 --json number,title,state,reviewDecision,baseRefName,headRefName,closingIssuesReferences,statusCheckRollup --repo #{@escaped_repo}")
    parse_array(json)
  end

  def pr_list_merged(limit: 10)
    json = run("gh pr list --author @me --state merged --limit #{limit} --json number,title,state,reviewDecision,baseRefName,headRefName,closingIssuesReferences --repo #{@escaped_repo}")
    parse_array(json)
  end

  def pr_view(number)
    json = run("gh pr view #{number} --json state,reviewDecision,statusCheckRollup --repo #{@escaped_repo}")
    parse_object(json)
  end

  def pr_list_by_branch(branch, state: "all", base: nil)
    cmd = "gh pr list --head #{Shellwords.escape(branch)} --state #{state} --limit 1 --json number,state,reviewDecision,baseRefName,closingIssuesReferences --repo #{@escaped_repo}"
    cmd += " --base #{Shellwords.escape(base)}" if base
    json = run(cmd)
    parse_array(json)
  end

  def issue_list_open
    json = run("gh issue list --assignee @me --state open --limit 100 --json number,title,state --repo #{@escaped_repo}")
    parse_array(json)
  end

  def issue_view(number)
    json = run("gh issue view #{number} --json number,state --repo #{@escaped_repo}")
    parse_object(json)
  end

  def review_threads(pr_number)
    owner, name = @repo.split("/", 2)
    query = "{ repository(owner: \"#{owner}\", name: \"#{name}\") { pullRequest(number: #{pr_number}) { reviewThreads(first: 100) { nodes { isResolved } } } } }"
    json = run("gh api graphql -f query=#{Shellwords.escape(query)}")
    data = parse_object(json)
    threads = data&.dig("data", "repository", "pullRequest", "reviewThreads", "nodes") || []
    threads.count { |t| !t["isResolved"] }
  end

  def review_threads_batch(pr_numbers)
    return {} if pr_numbers.empty?

    owner, name = @repo.split("/", 2)
    aliases = pr_numbers.map { |n| "pr#{n}: pullRequest(number: #{n}) { number reviewThreads(first: 100) { nodes { isResolved } } }" }
    query = "{ repository(owner: \"#{owner}\", name: \"#{name}\") { #{aliases.join(" ")} } }"
    json = run("gh api graphql -f query=#{Shellwords.escape(query)}")
    data = parse_object(json)
    repo_data = data&.dig("data", "repository") || {}

    pr_numbers.each_with_object({}) do |n, result|
      pr_data = repo_data["pr#{n}"]
      next if pr_data.blank?

      threads = pr_data.dig("reviewThreads", "nodes") || []
      result[n] = threads.count { |t| !t["isResolved"] }
    end
  end

  private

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
