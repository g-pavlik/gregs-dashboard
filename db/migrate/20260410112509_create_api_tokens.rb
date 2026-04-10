class CreateApiTokens < ActiveRecord::Migration[8.1]
  def change
    create_table :api_tokens do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false
      t.string :token_prefix, null: false
      t.string :token_digest, null: false
      t.datetime :last_used_at
      t.string :last_used_ip
      t.timestamps
    end

    add_index :api_tokens, :token_digest, unique: true
  end
end
