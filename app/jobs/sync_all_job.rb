class SyncAllJob < ApplicationJob
  def perform(project)
    run_forge_sync(project) unless forge_recently_synced?(project)
    WorkItem.refresh_importance_scores!(project.work_items.active)

    promote_tmux_items(project)
    archive_stale_items(project)
    link_stacks(project)
    rank_stacks(project)
    schedule_item_syncs(project)

    broadcast_refresh(project)
    schedule_prune_hook_events
  end

  private

  def broadcast_refresh(project)
    Turbo::StreamsChannel.broadcast_refresh_to(project.account)
  end

  def run_forge_sync(project)
    case project.forge
    when "github" then GithubSyncJob.perform_now(project)
    when "gitlab" then GitlabSyncJob.perform_now(project)
    end
  end

  def forge_recently_synced?(project)
    cache_key = "forge_sync:#{project.id}"
    return true if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 2.minutes)
    false
  end

  def promote_tmux_items(project)
    tmux_item_ids = project.work_item_branches.where.not(tmux_session: nil).select(:work_item_id)
    items_to_promote = project.work_items.active.unranked.where(id: tmux_item_ids)
    return if items_to_promote.empty?

    max_position = project.account.work_items.active.ranked.maximum(:priority_position) || 0

    items_to_promote.find_each do |item|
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
      WorkItemSyncJob.enqueue_for(item, wait: item.sync_interval)
    end

    tmux_item_ids = project.work_item_branches.where.not(tmux_session: nil).select(:work_item_id)
    project.work_items.active.unranked.where(id: tmux_item_ids).each do |item|
      WorkItemSyncJob.enqueue_for(item, wait: 5.minutes)
    end
  end

  def rank_stacks(project)
    WorkItem.rank_stacks!(project.account)
  end

  def schedule_prune_hook_events
    cache_key = "prune_hook_events_running"
    return if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 1.hour)
    PruneHookEventsJob.perform_later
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
