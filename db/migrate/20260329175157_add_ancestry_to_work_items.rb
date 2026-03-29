class AddAncestryToWorkItems < ActiveRecord::Migration[8.1]
  def change
    add_column :work_items, :ancestry, :string
    add_index :work_items, :ancestry
  end
end
