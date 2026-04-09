class AddImportanceScoreToWorkItems < ActiveRecord::Migration[8.1]
  def change
    add_column :work_items, :importance_score, :integer, default: 0, null: false
  end
end
