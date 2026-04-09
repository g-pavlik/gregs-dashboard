class TmuxPollJob < ApplicationJob
  POLL_INTERVAL = 5.seconds

  def perform(project)
    snapshot = project.work_item_branches.pluck(:id, :tmux_session).to_h

    TmuxSyncJob.new.perform(project)

    current = project.work_item_branches.pluck(:id, :tmux_session).to_h

    if current != snapshot
      WorkItem.refresh_importance_scores!(project.work_items.active)
      Turbo::StreamsChannel.broadcast_refresh_to(project)
    end

    self.class.set(wait: POLL_INTERVAL).perform_later(project)
  end
end
