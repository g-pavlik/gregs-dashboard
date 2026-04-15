class AddMainBranchToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :main_branch, :string
  end
end
