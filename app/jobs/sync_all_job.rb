class SyncAllJob < ApplicationJob
  def perform(project)
    BranchSyncJob.perform_now(project)
    GithubSyncJob.perform_now(project) unless github_recently_synced?(project)

    tmux_job = TmuxSyncJob.new
    tmux_job.perform(project)
    @tmux_sessions = tmux_job.tmux_sessions || {}

    promote_tmux_items(project)
    archive_stale_items(project)
    link_stacks(project)
    rank_stacks(project)
    schedule_item_syncs(project)

    broadcast_refresh(project)
    schedule_tmux_poll(project)
  end

  private

  def broadcast_refresh(project)
    Turbo::StreamsChannel.broadcast_refresh_to(project)
  end

  def github_recently_synced?(project)
    cache_key = "github_sync:#{project.id}"
    return true if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 2.minutes)
    false
  end

  def promote_tmux_items(project)
    return if @tmux_sessions.blank?

    max_position = project.work_items.active.ranked.maximum(:priority_position) || 0

    project.work_items.active.unranked.where(id: @tmux_sessions.keys).find_each do |item|
      max_position += 1
      item.update!(priority_position: max_position)
    end
  end

  def archive_stale_items(project)
    project.work_items.active.includes(:branches).find_each do |item|
      next if item.priority_position.present?
      next if item.branches.any? { |b| b.worktree_path.present? }
      next if item.gh_issue_state == "open"
      next if item.branches.any? { |b| b.gh_pr_state == "open" }
      next if item.branches.any? && item.branches.all? { |b| b.gh_pr_state.blank? } && item.gh_issue_state.blank?

      item.update!(archived: true)
    end
  end

  def schedule_item_syncs(project)
    project.work_items.active.ranked.each do |item|
      WorkItemSyncJob.set(wait: item.sync_interval).perform_later(item.id)
    end

    project.work_items.active.unranked.where(id: @tmux_sessions.keys).each do |item|
      WorkItemSyncJob.set(wait: 5.minutes).perform_later(item.id)
    end
  end

  def schedule_tmux_poll(project)
    cache_key = "tmux_poll_running:#{project.id}"
    return if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 1.minute)
    TmuxPollJob.set(wait: TmuxPollJob::POLL_INTERVAL).perform_later(project)
  end

  def rank_stacks(project)
    # Build the full ordered list: for each ranked root, insert its descendants
    # immediately after it, then re-number everything sequentially.
    ranked_roots = project.work_items.active.ranked.roots.order(:priority_position).to_a
    ordered = []
    ranked_roots.each do |root|
      ordered.concat(subtree_in_order(root))
    end

    # Also rank any unranked children whose parent is ranked
    ordered.each_with_index do |item, idx|
      next if item.priority_position == idx + 1
      item.update_column(:priority_position, idx + 1)
    end
  end

  def subtree_in_order(item)
    result = [item]
    item.children.includes(:branches).each do |child|
      result.concat(subtree_in_order(child))
    end
    result
  end

  def link_stacks(project)
    main = project.main_branch
    project.work_items.active.includes(:branches).find_each do |item|
      open_branch = item.branches.detect { |b| b.gh_pr_state == "open" }
      base = open_branch&.gh_pr_base_branch
      if base.present? && base != main
        parent_branch = project.work_item_branches.find_by(branch_name: base)
        parent = parent_branch&.work_item
        item.update!(parent: parent) if parent && item.parent != parent
      elsif item.ancestry.present?
        item.update!(parent: nil)
      end
    end
  end
end
