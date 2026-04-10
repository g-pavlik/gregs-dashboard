class CreateHookEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :hook_events do |t|
      t.references :account, null: false, foreign_key: true
      t.references :project, foreign_key: true
      t.string :hook_type, null: false
      t.string :source_ip
      t.string :status, null: false
      t.text :actions
      t.text :raw_payload
      t.datetime :created_at, null: false
    end

    add_index :hook_events, [:account_id, :created_at]
  end
end
