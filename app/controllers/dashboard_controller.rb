class DashboardController < ApplicationController
  def index
    if @project.persisted?
      SyncAllJob.perform_later(@project)

      tmux_job = TmuxSyncJob.new
      tmux_job.perform(@project)
      @tmux_sessions = tmux_job.tmux_sessions || {}

      @github_repo = @project.github_repo
      @ranked_items = flatten_with_children(@project.work_items.active.ranked.roots)
      unranked_roots = @project.work_items.active.unranked.roots
        .sort_by { |item| [-item.importance_score(@tmux_sessions), item.updated_at ? -item.updated_at.to_f : 0] }
      @unranked_items = flatten_with_children(unranked_roots)

      dangling = @project.work_items.where(archived: true).where(id: @tmux_sessions.keys)
      @dangling_items = dangling.any? ? dangling : WorkItem.none
    else
      @tmux_sessions = {}
      @ranked_items = []
      @unranked_items = []
      @dangling_items = WorkItem.none
    end
  end

  private

  def flatten_with_children(items)
    items.flat_map { |item| subtree_rows(item, 0) }
  end

  def subtree_rows(item, depth)
    rows = [{ item: item, depth: depth }]
    item.children.each do |child|
      rows.concat(subtree_rows(child, depth + 1))
    end
    rows
  end
end
