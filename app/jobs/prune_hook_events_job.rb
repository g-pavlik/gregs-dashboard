class PruneHookEventsJob < ApplicationJob
  def perform
    Account.find_each do |account|
      excess_ids = account.hook_events.order(created_at: :desc).offset(20).pluck(:id)
      HookEvent.where(id: excess_ids).delete_all if excess_ids.any?
    end

    self.class.set(wait: 1.hour).perform_later
  end
end
