class HookEventsController < ApplicationController
  def index
    @events = @account.hook_events.recent.includes(:project)
    @has_tmux_events = @account.hook_events.where(hook_type: "tmux").exists?
    @has_git_events = @account.hook_events.where(hook_type: "git").exists?
    @has_github_events = @account.hook_events.where(hook_type: "github").exists?
    @has_token = @account.api_tokens.any?
  end
end
