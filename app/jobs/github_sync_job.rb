class GithubSyncJob < ApplicationJob
  include ForgePollSync

  def perform(project)
    repo = project.github_repo
    return if repo.blank?
    return unless project.github?

    account = project.account
    return if account.github_token.blank?

    username = account.resolve_github_username!
    return if username.blank?

    client = GithubClient.new(repo, token: account.github_token, username: username)
    run_poll(project, client, "github_poll")
  end
end
