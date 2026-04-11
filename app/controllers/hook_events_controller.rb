class HookEventsController < ApplicationController
  def index
    @events = @account.hook_events.recent.includes(:project)
    @has_tmux_events = @account.hook_events.where(hook_type: "tmux").exists?
    @has_git_events = @account.hook_events.where(hook_type: "git").exists?
    @has_github_events = @account.hook_events.where(hook_type: "github").exists?
    @has_github_poll_events = @account.hook_events.where(hook_type: "github_poll").exists?
    @has_github_token = @account.github_token.present?
    @has_token = @account.api_tokens.any?
  end
end
