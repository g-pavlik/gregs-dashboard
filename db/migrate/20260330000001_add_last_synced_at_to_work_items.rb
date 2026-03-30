class AddLastSyncedAtToWorkItems < ActiveRecord::Migration[8.1]
  def change
    add_column :work_items, :last_synced_at, :datetime
  end
end
