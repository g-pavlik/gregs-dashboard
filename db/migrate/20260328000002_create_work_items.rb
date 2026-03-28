class CreateWorkItems < ActiveRecord::Migration[8.1]
  def change
    create_table :work_items do |t|
      t.references :project, null: false, foreign_key: true
      t.string :title
      t.string :branch_name
      t.string :worktree_path
      t.integer :gh_issue_number
      t.string :gh_issue_state
      t.integer :gh_pr_number
      t.string :gh_pr_state
      t.string :gh_pr_review_decision
      t.string :gh_pr_base_branch
      t.integer :priority_position
      t.boolean :archived, default: false
      t.timestamps
    end

    add_index :work_items, [:project_id, :branch_name], unique: true
  end
end
