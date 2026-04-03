class CreateWorkItemBranches < ActiveRecord::Migration[8.1]
  def up
    create_table :work_item_branches do |t|
      t.references :work_item, null: false, foreign_key: true
      t.references :project, null: false, foreign_key: true
      t.string :branch_name, null: false
      t.string :worktree_path
      t.integer :gh_pr_number
      t.string :gh_pr_state
      t.string :gh_pr_review_decision
      t.string :gh_pr_base_branch
      t.string :gh_pr_checks_state
      t.text :gh_pr_checks_failed
      t.integer :gh_pr_review_thread_count
      t.datetime :last_synced_at
      t.timestamps
    end

    add_index :work_item_branches, [:project_id, :branch_name], unique: true

    # Copy existing data
    execute <<~SQL
      INSERT INTO work_item_branches (
        work_item_id, project_id, branch_name, worktree_path,
        gh_pr_number, gh_pr_state, gh_pr_review_decision, gh_pr_base_branch,
        gh_pr_checks_state, gh_pr_checks_failed, gh_pr_review_thread_count,
        last_synced_at, created_at, updated_at
      )
      SELECT
        id, project_id, branch_name, worktree_path,
        gh_pr_number, gh_pr_state, gh_pr_review_decision, gh_pr_base_branch,
        gh_pr_checks_state, gh_pr_checks_failed, gh_pr_review_thread_count,
        last_synced_at, created_at, updated_at
      FROM work_items
      WHERE branch_name IS NOT NULL AND branch_name != ''
    SQL

    # Remove old columns from work_items
    remove_index :work_items, [:project_id, :branch_name]
    remove_column :work_items, :branch_name
    remove_column :work_items, :worktree_path
    remove_column :work_items, :gh_pr_number
    remove_column :work_items, :gh_pr_state
    remove_column :work_items, :gh_pr_review_decision
    remove_column :work_items, :gh_pr_base_branch
    remove_column :work_items, :gh_pr_checks_state
    remove_column :work_items, :gh_pr_checks_failed
    remove_column :work_items, :gh_pr_review_thread_count
    remove_column :work_items, :last_synced_at
  end

  def down
    add_column :work_items, :branch_name, :string
    add_column :work_items, :worktree_path, :string
    add_column :work_items, :gh_pr_number, :integer
    add_column :work_items, :gh_pr_state, :string
    add_column :work_items, :gh_pr_review_decision, :string
    add_column :work_items, :gh_pr_base_branch, :string
    add_column :work_items, :gh_pr_checks_state, :string
    add_column :work_items, :gh_pr_checks_failed, :text
    add_column :work_items, :gh_pr_review_thread_count, :integer
    add_column :work_items, :last_synced_at, :datetime
    add_index :work_items, [:project_id, :branch_name], unique: true

    execute <<~SQL
      UPDATE work_items
      SET branch_name = (SELECT branch_name FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          worktree_path = (SELECT worktree_path FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_number = (SELECT gh_pr_number FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_state = (SELECT gh_pr_state FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_review_decision = (SELECT gh_pr_review_decision FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_base_branch = (SELECT gh_pr_base_branch FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_checks_state = (SELECT gh_pr_checks_state FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_checks_failed = (SELECT gh_pr_checks_failed FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          gh_pr_review_thread_count = (SELECT gh_pr_review_thread_count FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1),
          last_synced_at = (SELECT last_synced_at FROM work_item_branches WHERE work_item_branches.work_item_id = work_items.id LIMIT 1)
    SQL

    drop_table :work_item_branches
  end
end
