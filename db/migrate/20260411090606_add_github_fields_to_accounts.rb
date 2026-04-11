class AddGithubFieldsToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :github_token, :string
    add_column :accounts, :github_username, :string
  end
end
