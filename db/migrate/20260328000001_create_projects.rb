class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects do |t|
      t.string :name, null: false
      t.string :path, null: false
      t.string :tmux_socket_path

      t.timestamps
    end
  end
end
