class AddAccountIdToProjects < ActiveRecord::Migration[8.1]
  def up
    add_reference :projects, :account, null: true, foreign_key: true

    # Create a default account and assign all existing projects to it
    account_id = execute("INSERT INTO accounts (created_at, updated_at) VALUES (datetime('now'), datetime('now')) RETURNING id").first["id"]
    execute("UPDATE projects SET account_id = #{account_id} WHERE account_id IS NULL")

    change_column_null :projects, :account_id, false
  end

  def down
    remove_reference :projects, :account
  end
end
