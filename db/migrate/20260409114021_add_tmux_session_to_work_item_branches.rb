class AddTmuxSessionToWorkItemBranches < ActiveRecord::Migration[8.1]
  def change
    add_column :work_item_branches, :tmux_session, :string
  end
end
