class SyncAllJob < ApplicationJob
  include DashboardBroadcaster

  def perform(project)
    BranchSyncJob.perform_now(project)
    GithubSyncJob.perform_now(project)

    tmux_job = TmuxSyncJob.new
    tmux_job.perform(project)
    @tmux_sessions = tmux_job.tmux_sessions || {}

    promote_tmux_items(project)
    archive_stale_items(project)
    link_stacks(project)
    schedule_item_syncs(project)

    broadcast_cells(project)
    DanglingSessionsJob.perform_now(project, @tmux_sessions)
    schedule_dangling_check(project)
  end

  private

  def broadcast_cells(project)
    project.work_items.active.find_each do |item|
      broadcast_tmux_cell(project, item, @tmux_sessions)
      broadcast_pr_cell(project, item)
      broadcast_issue_cell(project, item)
      broadcast_status_cell(project, item)
    end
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
    project.work_items.active.where(branch_name: nil).or(
      project.work_items.active.where.not(branch_name: nil).where(
        "branch_name NOT IN (?)", project.work_items.active.where.not(branch_name: nil).pluck(:branch_name)
      )
    )
    # Archive items with no branch, no open issue, and no open PR
    project.work_items.active.find_each do |item|
      next if item.priority_position.present?
      next if item.branch_name.present? && item.worktree_path.present?
      next if item.gh_issue_state == "open"
      next if item.gh_pr_state == "open"
      next if item.branch_name.present? # keep branch-only items active

      item.update!(archived: true)
    end
  end

  def schedule_item_syncs(project)
    project.work_items.active.ranked.each do |item|
      WorkItemSyncJob.set(wait: item.priority_position * 5.minutes).perform_later(item.id)
    end
  end

  def schedule_dangling_check(project)
    has_dangling = project.work_items.where(archived: true).where.not(worktree_path: nil).exists?
    DanglingSessionsJob.set(wait: 1.minute).perform_later(project) if has_dangling
  end

  def link_stacks(project)
    main = project.main_branch
    project.work_items.active.find_each do |item|
      base = item.gh_pr_base_branch
      if base.present? && base != main
        parent = project.work_items.find_by(branch_name: base)
        item.update!(parent: parent) if parent && item.parent != parent
      elsif item.ancestry.present?
        item.update!(parent: nil)
      end
    end
  end
end
