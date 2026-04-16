class AddForgeToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :forge, :string
  end
end
