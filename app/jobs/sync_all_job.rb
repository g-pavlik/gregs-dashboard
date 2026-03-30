class SyncAllJob < ApplicationJob
  attr_reader :tmux_sessions

  def perform(project)
    BranchSyncJob.perform_now(project)
    GithubSyncJob.perform_now(project)

    tmux_job = TmuxSyncJob.new
    tmux_job.perform(project)
    @tmux_sessions = tmux_job.tmux_sessions || {}

    archive_stale_items(project)
    link_stacks(project)
    schedule_item_syncs(project)
  end

  private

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
