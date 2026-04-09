class DashboardController < ApplicationController
  PER_PAGE = 5

  def index
    if @project.persisted?
      enqueue_sync

      @github_repo = @project.github_repo
      @ranked_stacks = group_into_stacks(flatten_with_children(@project.work_items.active.ranked.roots.includes(:branches)))

      unranked_roots = @project.work_items.active.unranked.roots.includes(:branches).by_importance
      @unranked_page = [params.fetch(:unranked_page, 1).to_i, 1].max
      @unranked_total_pages = [(unranked_roots.count / PER_PAGE.to_f).ceil, 1].max
      @unranked_page = [@unranked_page, @unranked_total_pages].min
      @unranked_stacks = group_into_stacks(
        flatten_with_children(unranked_roots.offset((@unranked_page - 1) * PER_PAGE).limit(PER_PAGE))
      )
    else
      @ranked_stacks = []
      @unranked_stacks = []
      @unranked_page = 1
      @unranked_total_pages = 1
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
