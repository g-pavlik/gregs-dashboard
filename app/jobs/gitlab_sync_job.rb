class GitlabSyncJob < ApplicationJob
  include ForgePollSync

  def perform(project)
    repo = project.github_repo
    return if repo.blank?
    return unless project.gitlab?

    account = project.account
    return if account.gitlab_token.blank?

    username = account.resolve_gitlab_username!
    return if username.blank?

    client = GitlabClient.new(repo, token: account.gitlab_token, username: username)
    run_poll(project, client, "gitlab_poll")
  end
end
