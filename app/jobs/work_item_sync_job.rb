class WorkItemSyncJob < ApplicationJob
  # Schedule with dedup: no-op if another job for this item is already
  # pending (scheduled, ready, or claimed) in SolidQueue.
  def self.enqueue_for(item, wait:)
    return false if pending?(item.id)
    set(wait: wait).perform_later(item.id)
    true
  end

  def self.pending?(work_item_id)
    SolidQueue::Job
      .where(class_name: name, finished_at: nil)
      .where("json_extract(arguments, '$.arguments[0]') = ?", work_item_id)
      .exists?
  end

  def perform(work_item_id)
    item = WorkItem.includes(:branches).find_by(id: work_item_id)
    return if item.nil? || item.archived?

    client = item.project.forge_client
    return if client.nil?

    any_branch_changed = false
    item.branches.each do |branch|
      next if recently_synced?(branch)

      if branch.gh_pr_number.present?
        sync_pr(branch, client)
        sync_review_threads(branch, client)
      elsif branch.branch_name.present? && item.gh_issue_number.blank?
        discover_merged_pr(branch, client)
      end

      any_branch_changed = true if branch.changed?
      branch.update!(last_synced_at: Time.current)
    end

    sync_issue(item, client) if item.gh_issue_number.present?

    changed = item.changed? || any_branch_changed
    item.save! if item.changed?

    if changed
      item.refresh_importance_score!
      Turbo::StreamsChannel.broadcast_refresh_to(item.project.account)
    end
    reschedule(item)
  end

  private

  def recently_synced?(branch)
    return false if branch.last_synced_at.nil?
    branch.last_synced_at > 4.minutes.ago
  end

  def sync_pr(branch, client)
    data = client.pr_view(branch.gh_pr_number)
    return if data.blank?

    branch.gh_pr_state = data["state"]&.downcase
    branch.gh_pr_review_decision = data["reviewDecision"]&.downcase.presence
    checks = derive_checks(data["statusCheckRollup"])
    branch.gh_pr_checks_state = checks[:state]
    branch.gh_pr_checks_failed = checks[:failed]
  end

  def sync_review_threads(branch, client)
    branch.gh_pr_review_thread_count = client.review_threads(branch.gh_pr_number)
  end

  def sync_issue(item, client)
    data = client.issue_view(item.gh_issue_number)
    return if data.blank?

    item.gh_issue_state = data["state"]&.downcase
  end

  def reschedule(item)
    item.reload
    return if item.archived? || item.priority_position.nil?

    self.class.enqueue_for(item, wait: item.sync_interval)
  end

  def derive_checks(rollup)
    contexts = rollup.is_a?(Array) ? rollup : rollup&.dig("contexts")
    return {} if contexts.blank?

    by_name = {}
    contexts.each { |c| by_name[c["name"]] = c }
    checks = by_name.values

    failed = checks.select { |c| c["conclusion"]&.downcase == "failure" }.map { |c| c["name"] }
    state = if checks.any? { |c| c["status"]&.downcase != "completed" }
              "pending"
            elsif failed.any?
              "failure"
            else
              "success"
            end

    { state: state, failed: failed.join(", ").presence }
  end

  def discover_merged_pr(branch, client)
    main_branch = branch.work_item.project.main_branch
    return if main_branch.blank?

    prs = client.pr_list_by_branch(branch.branch_name, state: "merged", base: main_branch)
    pr = prs.first
    return if pr.blank?

    branch.gh_pr_number = pr["number"]
    branch.gh_pr_state = pr["state"]&.downcase
  end
end
