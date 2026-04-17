class AddGitlabFieldsToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :gitlab_token, :string
    add_column :accounts, :gitlab_username, :string
  end
end
