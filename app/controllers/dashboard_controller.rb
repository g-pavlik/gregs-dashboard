class DashboardController < ApplicationController
  include WorkItemGrouping

  def index
    enqueue_syncs
    @show_project = @visible_project_ids.size > 1
    @single_project = @account.projects.visible.first if @visible_project_ids.size == 1
    @ranked_stacks = group_into_stacks(
      flatten_with_children(visible_work_items.active.ranked.roots.includes(:branches))
    )
  end

  private

  def enqueue_syncs
    return unless @account
    @account.projects.visible.find_each do |project|
      cache_key = "sync_all_enqueued:#{project.id}"
      next if Rails.cache.read(cache_key)
      Rails.cache.write(cache_key, true, expires_in: 30.seconds)
      SyncAllJob.perform_later(project)
    end
  end
end
