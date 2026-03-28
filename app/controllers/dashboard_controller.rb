class DashboardController < ApplicationController
  def index
    @tmux_sessions = {}

    if @project.persisted?
      sync_job = SyncAllJob.new
      sync_job.perform(@project)
      @tmux_sessions = sync_job.tmux_sessions || {}
    end

    @work_items = load_work_items
  end

  private

  def load_work_items
    return [] unless @project.persisted?

    @project.work_items.active.ranked.to_a +
      @project.work_items.active.unranked.order(updated_at: :desc).to_a
  end
end
