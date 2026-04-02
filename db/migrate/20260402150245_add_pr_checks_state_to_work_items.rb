class AddPrChecksStateToWorkItems < ActiveRecord::Migration[8.1]
  def change
    add_column :work_items, :gh_pr_checks_state, :string
  end
end
