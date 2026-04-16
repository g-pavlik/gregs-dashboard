class AddGithubRepoToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :github_repo, :string
  end
end
