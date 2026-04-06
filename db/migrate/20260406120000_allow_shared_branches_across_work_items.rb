class AllowSharedBranchesAcrossWorkItems < ActiveRecord::Migration[8.1]
  def change
    remove_index :work_item_branches, [:project_id, :branch_name]
    add_index :work_item_branches, [:work_item_id, :branch_name], unique: true
    add_index :work_item_branches, [:project_id, :branch_name]
  end
end
