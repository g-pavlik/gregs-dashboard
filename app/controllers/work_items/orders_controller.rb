module WorkItems
  class OrdersController < ApplicationController
    def update
      ids = params[:ids] || []

      ActiveRecord::Base.transaction do
        ids.each_with_index do |id, index|
          @project.work_items.where(id: id).update_all(priority_position: index + 1)
        end

        @project.work_items.where.not(id: ids).update_all(priority_position: nil)
      end

      schedule_item_syncs

      head :ok
    end

    private

    def schedule_item_syncs
      @project.work_items.ranked.each do |item|
        WorkItemSyncJob.set(wait: item.priority_position * 5.minutes).perform_later(item.id)
      end
    end
  end
end
