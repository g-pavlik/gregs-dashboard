class WorkItemSyncJob < ApplicationJob
  def perform(work_item_id)
    item = WorkItem.find_by(id: work_item_id)
    return if item.nil? || item.archived? || item.priority_position.nil?
    return if recently_synced?(item)

    repo = item.project.github_repo
    return if repo.blank?

    client = GithubClient.new(repo)

    if item.gh_pr_number.present?
      sync_pr(item, client)
      sync_review_threads(item, client)
    end
    sync_issue(item, client) if item.gh_issue_number.present?
    discover_merged_pr(item, client) if item.branch_name.present? && item.gh_pr_number.blank? && item.gh_issue_number.blank?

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

  def sync_pr(item, client)
    data = client.pr_view(item.gh_pr_number)
    return if data.blank?

    item.gh_pr_state = data["state"]&.downcase
    item.gh_pr_review_decision = data["reviewDecision"]&.downcase.presence
    item.gh_pr_checks_state = derive_checks_state(data["statusCheckRollup"])
  end

  def sync_review_threads(item, client)
    item.gh_pr_review_thread_count = client.review_threads(item.gh_pr_number)
  end

  def sync_issue(item, client)
    data = client.issue_view(item.gh_issue_number)
    return if data.blank?

    item.gh_issue_state = data["state"]&.downcase
  end

  def reschedule(item)
    item.reload
    return if item.archived? || item.priority_position.nil?

    self.class.set(wait: item.priority_position * 5.minutes).perform_later(item.id)
  end

  def derive_checks_state(rollup)
    contexts = rollup.is_a?(Array) ? rollup : rollup&.dig("contexts")
    return nil if contexts.blank?
    return "failure" if contexts.any? { |c| c["conclusion"]&.downcase == "failure" }
    return "pending" if contexts.any? { |c| c["status"]&.downcase != "completed" }
    "success"
  end

  def discover_merged_pr(item, client)
    main_branch = item.project.main_branch
    return if main_branch.blank?

    prs = client.pr_list_by_branch(item.branch_name, state: "merged", base: main_branch)
    pr = prs.first
    return if pr.blank?

    item.gh_pr_number = pr["number"]
    item.gh_pr_state = pr["state"]&.downcase
  end
end
