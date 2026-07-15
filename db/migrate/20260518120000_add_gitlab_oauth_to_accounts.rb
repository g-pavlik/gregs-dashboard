class AddGitlabOauthToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :gitlab_uid, :string
    add_column :accounts, :gitlab_avatar_url, :string
    add_index :accounts, :gitlab_uid, unique: true
  end
end
