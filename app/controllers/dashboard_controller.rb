class DashboardController < ApplicationController
  def index
    @tmux_sessions = {}

    if @project.persisted?
      sync_job = SyncAllJob.new
      sync_job.perform(@project)
      @tmux_sessions = sync_job.tmux_sessions || {}
    end

    if @project.persisted?
      @ranked_items = @project.work_items.active.ranked.to_a
      @unranked_items = @project.work_items.active.unranked.order(updated_at: :desc).to_a
    else
      @ranked_items = []
      @unranked_items = []
    end
  end
end
