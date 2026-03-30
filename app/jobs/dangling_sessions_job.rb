class DanglingSessionsJob < ApplicationJob
  include DashboardBroadcaster

  def perform(project, tmux_sessions = nil)
    fresh_check = tmux_sessions.nil?

    if fresh_check
      tmux_job = TmuxSyncJob.new
      tmux_job.perform(project)
      tmux_sessions = tmux_job.tmux_sessions || {}
    end

    dangling_items = project.work_items.where(archived: true)
      .where(id: tmux_sessions.keys)

    html = DashboardController.render(
      partial: "dashboard/dangling_sessions",
      locals: { items: dangling_items, tmux_sessions: tmux_sessions, github_repo: project.github_repo }
    )

    Turbo::StreamsChannel.broadcast_replace_to(
      project,
      target: "dangling-sessions",
      html: html
    )

    # Re-check every minute while dangling sessions exist
    if dangling_items.any? && fresh_check
      self.class.set(wait: 1.minute).perform_later(project)
    end
  end
end
