class WorkItemSyncJob < ApplicationJob
  include DashboardBroadcaster

  def perform(work_item_id)
    item = WorkItem.find_by(id: work_item_id)
    return if item.nil? || item.archived? || item.priority_position.nil?
    return if recently_synced?(item)

    repo = derive_repo(item.project)
    return if repo.blank?

    sync_pr(item, repo) if item.gh_pr_number.present?
    sync_issue(item, repo) if item.gh_issue_number.present?
    discover_merged_pr(item, repo) if item.branch_name.present? && item.gh_pr_number.blank? && item.gh_issue_number.blank?

    changed_fields = item.changes.keys
    item.update!(last_synced_at: Time.current)

    broadcast_changed_cells(item, changed_fields)
    reschedule(item)
  end

  private

  def broadcast_changed_cells(item, changed_fields)
    project = item.project
    broadcast_pr_cell(project, item) if (changed_fields & %w[gh_pr_state gh_pr_review_decision gh_pr_number]).any?
    broadcast_issue_cell(project, item) if (changed_fields & %w[gh_issue_state gh_issue_number]).any?
    broadcast_status_cell(project, item) if (changed_fields & %w[gh_pr_state gh_issue_state gh_pr_number]).any?
  end

  def recently_synced?(item)
    return false if item.last_synced_at.nil?

    min_interval = [(item.priority_position * 5) - 1, 1].max.minutes
    item.last_synced_at > min_interval.ago
  end

  def sync_pr(item, repo)
    json = `gh pr view #{item.gh_pr_number} --json state,reviewDecision --repo #{Shellwords.escape(repo)} 2>/dev/null`
    data = parse_json(json)
    return if data.blank?

    item.gh_pr_state = data["state"]&.downcase
    item.gh_pr_review_decision = data["reviewDecision"]&.downcase.presence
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
