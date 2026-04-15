class DashboardController < ApplicationController
  include WorkItemGrouping

  def index
    if @project.persisted?
      enqueue_sync

      @github_repo = @project.github_repo
      @ranked_stacks = group_into_stacks(flatten_with_children(@project.work_items.active.ranked.roots.includes(:branches)))
    else
      @ranked_stacks = []
    end
  end

  private

  def enqueue_sync
    cache_key = "sync_all_enqueued:#{@project.id}"
    return if Rails.cache.read(cache_key)
    Rails.cache.write(cache_key, true, expires_in: 30.seconds)
    SyncAllJob.perform_later(@project)
  end
end
