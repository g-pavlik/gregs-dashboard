class DanglingSessionsJob < ApplicationJob
  def perform(project)
    tmux_job = TmuxSyncJob.new
    tmux_job.perform(project)
    tmux_sessions = tmux_job.tmux_sessions || {}

    dangling = project.work_items.where(archived: true).where(id: tmux_sessions.keys)

    Turbo::StreamsChannel.broadcast_refresh_to(project)

    # Re-check every minute while dangling sessions exist
    self.class.set(wait: 1.minute).perform_later(project) if dangling.any?
  end
end
