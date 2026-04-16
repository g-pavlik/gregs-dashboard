class AddMultiProjectSupport < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :visible, :boolean, default: true, null: false

    change_column_null :projects, :path, true
    change_column_null :projects, :name, true

    remove_column :projects, :tmux_socket_path, :string

    add_index :projects, [:account_id, :github_repo], unique: true,
              where: "github_repo IS NOT NULL", name: "index_projects_on_account_github_repo"
  end
end
