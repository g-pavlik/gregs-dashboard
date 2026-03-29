class DashboardController < ApplicationController
  def index
    @tmux_sessions = {}

    if @project.persisted?
      sync_job = SyncAllJob.new
      sync_job.perform(@project)
      @tmux_sessions = sync_job.tmux_sessions || {}
    end

    if @project.persisted?
      @ranked_items = flatten_with_children(@project.work_items.active.ranked.roots)
      @unranked_items = flatten_with_children(@project.work_items.active.unranked.roots.order(updated_at: :desc))
    else
      @ranked_items = []
      @unranked_items = []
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
