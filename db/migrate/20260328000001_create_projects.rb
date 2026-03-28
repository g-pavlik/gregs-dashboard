class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects do |t|
      t.string :name, null: false
      t.string :path, null: false
      t.string :tmux_socket_dir
      t.string :main_branch, null: false, default: "master"

      t.timestamps
    end
  end
end
