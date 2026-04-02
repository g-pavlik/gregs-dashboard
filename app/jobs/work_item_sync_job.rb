class WorkItemSyncJob < ApplicationJob
  def perform(work_item_id)
    item = WorkItem.find_by(id: work_item_id)
    return if item.nil? || item.archived? || item.priority_position.nil?
    return if recently_synced?(item)

    repo = derive_repo(item.project)
    return if repo.blank?

    if item.gh_pr_number.present?
      sync_pr(item, repo)
      sync_review_threads(item, repo)
    end
    sync_issue(item, repo) if item.gh_issue_number.present?
    discover_merged_pr(item, repo) if item.branch_name.present? && item.gh_pr_number.blank? && item.gh_issue_number.blank?

    changed = item.changed?
    item.update!(last_synced_at: Time.current)

    Turbo::StreamsChannel.broadcast_refresh_to(item.project) if changed
    reschedule(item)
  end

  private

  def recently_synced?(item)
    return false if item.last_synced_at.nil?

    min_interval = [(item.priority_position * 5) - 1, 1].max.minutes
    item.last_synced_at > min_interval.ago
  end

  def sync_pr(item, repo)
    json = `gh pr view #{item.gh_pr_number} --json state,reviewDecision,statusCheckRollup --repo #{Shellwords.escape(repo)} 2>/dev/null`
    data = parse_json(json)
    return if data.blank?

    item.gh_pr_state = data["state"]&.downcase
    item.gh_pr_review_decision = data["reviewDecision"]&.downcase.presence
    item.gh_pr_checks_state = derive_checks_state(data["statusCheckRollup"])
  end

  def sync_issue(item, repo)
    json = `gh issue view #{item.gh_issue_number} --json state --repo #{Shellwords.escape(repo)} 2>/dev/null`
    data = parse_json(json)
    return if data.blank?

    item.gh_issue_state = data["state"]&.downcase
  end

  def reschedule(item)
    item.reload
    return if item.archived? || item.priority_position.nil?

    self.class.set(wait: item.priority_position * 5.minutes).perform_later(item.id)
  end

  def sync_review_threads(item, repo)
    owner, name = repo.split("/", 2)
    query = "{ repository(owner: \"#{owner}\", name: \"#{name}\") { pullRequest(number: #{item.gh_pr_number}) { reviewThreads(first: 100) { nodes { isResolved } } } } }"
    json = `gh api graphql -f query=#{Shellwords.escape(query)} 2>/dev/null`
    data = parse_json(json)
    return if data.blank?

    threads = data.dig("data", "repository", "pullRequest", "reviewThreads", "nodes") || []
    item.gh_pr_review_thread_count = threads.count { |t| !t["isResolved"] }
  end

  def derive_checks_state(rollup)
    contexts = rollup.is_a?(Array) ? rollup : rollup&.dig("contexts")
    return nil if contexts.blank?
    return "failure" if contexts.any? { |c| c["conclusion"]&.downcase == "failure" }
    return "pending" if contexts.any? { |c| c["status"]&.downcase != "completed" }
    "success"
  end

  def derive_repo(project)
    path = Shellwords.escape(project.path)
    url = `git -C #{path} remote get-url origin 2>/dev/null`.strip
    return nil if url.blank?

    case url
    when %r{github\.com[:/](.+?)(?:\.git)?$}
      $1
    end
  end

  def discover_merged_pr(item, repo)
    branch = Shellwords.escape(item.branch_name)
    main_branch = item.project.main_branch
    return if main_branch.blank?

    main = Shellwords.escape(main_branch)
    json = `gh pr list --head #{branch} --state merged --base #{main} --json number,state --limit 1 --repo #{Shellwords.escape(repo)} 2>/dev/null`
    data = parse_json(json)
    return if data.blank?

    pr = data.first
    return if pr.blank?

    item.gh_pr_number = pr["number"]
    item.gh_pr_state = pr["state"]&.downcase
  end

  def parse_json(json)
    return nil if json.blank?
    JSON.parse(json)
  rescue JSON::ParserError
    nil
  end
end
