class TmuxPollJob < ApplicationJob
  POLL_INTERVAL = 5.seconds

  def perform(project)
    tmux_job = TmuxSyncJob.new
    tmux_job.perform(project)
    new_sessions = tmux_job.tmux_sessions || {}

    cache_key = "tmux_sessions:#{project.id}"
    previous = Rails.cache.read(cache_key) || {}

    if new_sessions != previous
      Rails.cache.write(cache_key, new_sessions)
      Turbo::StreamsChannel.broadcast_refresh_to(project)
    end

    self.class.set(wait: POLL_INTERVAL).perform_later(project)
  end
end
