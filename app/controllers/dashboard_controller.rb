class DashboardController < ApplicationController
  def index
    if @project.persisted?
      enqueue_sync

      tmux_job = TmuxSyncJob.new
      tmux_job.perform(@project)
      @tmux_sessions = tmux_job.tmux_sessions || {}
      @branch_tmux_sessions = tmux_job.branch_tmux_sessions || {}

      @github_repo = @project.github_repo
      @ranked_stacks = group_into_stacks(flatten_with_children(@project.work_items.active.ranked.roots.includes(:branches)))
      unranked_roots = @project.work_items.active.unranked.roots.includes(:branches)
        .sort_by { |item| [-item.importance_score(@tmux_sessions), item.updated_at ? -item.updated_at.to_f : 0] }
      @unranked_stacks = group_into_stacks(flatten_with_children(unranked_roots))
    else
      @tmux_sessions = {}
      @branch_tmux_sessions = {}
      @ranked_stacks = []
      @unranked_stacks = []
    end
  end

  private

  def enqueue_sync
    cache_key = "sync_all_enqueued:#{@project.id}"
    return if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 30.seconds)
    SyncAllJob.perform_later(@project)
  end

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

  # Group flat entries into stacks: each stack starts with a depth-0 root
  def group_into_stacks(entries)
    stacks = []
    entries.each do |entry|
      if entry[:depth] == 0
        stacks << [entry]
      else
        stacks.last << entry
      end
    end
    stacks
  end
end
