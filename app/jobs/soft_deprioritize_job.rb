class SoftDeprioritizeJob < ApplicationJob
  # Scheduled by WorkItemsController#soft_deprioritize with a 1-minute delay.
  # The delay lets the tmux session-closed hook land first: if the session is
  # still alive when we run, the stop never happened (or work resumed) — leave
  # the item alone. Otherwise drop it from the priorities list.
  def perform(work_item_id)
    item = WorkItem.find_by(id: work_item_id)
    return unless item
    return if item.priority_position.nil?
    return if item.branches.any? { |b| b.tmux_session.present? }

    item.update!(priority_position: nil)
    account = item.project.account
    WorkItem.rank_stacks!(account)
    Turbo::StreamsChannel.broadcast_refresh_to(account)
  end
end
