class GithubSyncJob < ApplicationJob
  def perform(project)
    repo = derive_repo(project)
    return if repo.blank?

    sync_prs(project, repo)
    discover_prs_from_branches(project, repo)
    sync_review_threads(project, repo)
    sync_issues(project, repo)
    discover_issues_from_branches(project, repo)
  end

  private

  def derive_repo(project)
    path = Shellwords.escape(project.path)
    url = `git -C #{path} remote get-url origin 2>/dev/null`.strip
    return nil if url.blank?

    case url
    when %r{github\.com[:/](.+?)(?:\.git)?$}
      $1
    end
  end

  def sync_prs(project, repo)
    json = `gh pr list --author @me --state open --limit 100 --json number,title,state,reviewDecision,baseRefName,headRefName,closingIssuesReferences,statusCheckRollup --repo #{Shellwords.escape(repo)} 2>/dev/null`
    prs = parse_json(json)

    prs.each do |pr|
      item = project.work_items.find_or_initialize_by(branch_name: pr["headRefName"])
      item.title ||= pr["title"]
      item.gh_pr_number = pr["number"]
      item.gh_pr_state = pr["state"]&.downcase
      item.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
      item.gh_pr_base_branch = pr["baseRefName"]
      item.gh_pr_checks_state = derive_checks_state(pr["statusCheckRollup"])
      link_closing_issues(item, pr["closingIssuesReferences"])
      item.save!
    end
  end

  def sync_review_threads(project, repo)
    items = project.work_items.active.where.not(gh_pr_number: nil)
    return if items.empty?

    owner, name = repo.split("/", 2)
    aliases = items.map { |item| "pr#{item.gh_pr_number}: pullRequest(number: #{item.gh_pr_number}) { number reviewThreads(first: 100) { nodes { isResolved } } }" }
    query = "{ repository(owner: \"#{owner}\", name: \"#{name}\") { #{aliases.join(" ")} } }"
    json = `gh api graphql -f query=#{Shellwords.escape(query)} 2>/dev/null`
    data = parse_json_object(json)
    return if data.blank?

    repo_data = data.dig("data", "repository") || {}
    items.each do |item|
      pr_data = repo_data["pr#{item.gh_pr_number}"]
      next if pr_data.blank?

      threads = pr_data.dig("reviewThreads", "nodes") || []
      count = threads.count { |t| !t["isResolved"] }
      item.update!(gh_pr_review_thread_count: count)
    end
  end

  def sync_issues(project, repo)
    json = `gh issue list --assignee @me --state open --limit 100 --json number,title,state --repo #{Shellwords.escape(repo)} 2>/dev/null`
    issues = parse_json(json)

    issues.each do |issue|
      item = find_item_for_issue(project, issue["number"])

      if item
        item.gh_issue_number = issue["number"]
        item.gh_issue_state = issue["state"]&.downcase
        item.title ||= issue["title"]
        item.save!
      else
        project.work_items.create!(
          title: issue["title"],
          gh_issue_number: issue["number"],
          gh_issue_state: issue["state"]&.downcase
        )
      end
    end
  end

  def find_item_for_issue(project, issue_number)
    # Match by existing gh_issue_number
    item = project.work_items.find_by(gh_issue_number: issue_number)
    return item if item

    # Match by branch prefix (e.g. "123-foo" → issue #123)
    project.work_items.where("branch_name LIKE ?", "#{issue_number}-%").first
  end

  def discover_prs_from_branches(project, repo)
    project.work_items.active.where(gh_pr_number: nil).where.not(branch_name: nil).find_each do |item|
      branch = Shellwords.escape(item.branch_name)
      json = `gh pr list --head #{branch} --state all --limit 1 --json number,state,reviewDecision,baseRefName,closingIssuesReferences --repo #{Shellwords.escape(repo)} 2>/dev/null`
      prs = parse_json(json)
      pr = prs.first
      next if pr.blank?

      item.gh_pr_number = pr["number"]
      item.gh_pr_state = pr["state"]&.downcase
      item.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
      item.gh_pr_base_branch = pr["baseRefName"]
      link_closing_issues(item, pr["closingIssuesReferences"])
      item.save!
    end
  end

  def discover_issues_from_branches(project, repo)
    project.work_items.active.where(gh_issue_number: nil).where.not(branch_name: nil).find_each do |item|
      issue_number = item.branch_name[/\A(\d+)-/, 1]&.to_i
      next unless issue_number

      json = `gh issue view #{issue_number} --json number,state --repo #{Shellwords.escape(repo)} 2>/dev/null`
      issue = parse_json_object(json)
      next if issue.blank?

      item.update!(
        gh_issue_number: issue["number"],
        gh_issue_state: issue["state"]&.downcase
      )
    end
  end

  def derive_checks_state(rollup)
    contexts = rollup.is_a?(Array) ? rollup : rollup&.dig("contexts")
    return nil if contexts.blank?
    return "failure" if contexts.any? { |c| c["conclusion"]&.downcase == "failure" }
    return "pending" if contexts.any? { |c| c["status"]&.downcase != "completed" }
    "success"
  end

  def link_closing_issues(item, closing_refs)
    return if closing_refs.blank?

    first_issue = closing_refs.first
    return unless first_issue

    item.gh_issue_number ||= first_issue["number"]
    item.gh_issue_state ||= first_issue["state"]&.downcase
  end

  def parse_json(json)
    return [] if json.blank?
    JSON.parse(json)
  rescue JSON::ParserError
    []
  end

  def parse_json_object(json)
    return nil if json.blank?
    JSON.parse(json)
  rescue JSON::ParserError
    nil
  end
end
