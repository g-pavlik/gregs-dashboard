Before do
  @original_sync_all_perform = SyncAllJob.instance_method(:perform)
  SyncAllJob.define_method(:perform) { |_project| }

  # Stub GitHub username resolution to avoid real HTTP calls
  @original_resolve_username = Account.instance_method(:resolve_github_username!)
  Account.define_method(:resolve_github_username!) { github_username }
end

After do
  SyncAllJob.define_method(:perform, @original_sync_all_perform) if @original_sync_all_perform
  Account.define_method(:resolve_github_username!, @original_resolve_username) if @original_resolve_username
end

Before("@tmux_sessions") do
  @original_tmux_perform = TmuxSyncJob.instance_method(:perform)
end

After("@tmux_sessions") do
  TmuxSyncJob.define_method(:perform, @original_tmux_perform) if @original_tmux_perform
end

Before("@stub_github_repo") do
  @original_github_repo = Project.instance_method(:github_repo)
  Project.define_method(:github_repo) { "testowner/testrepo" }
end

After("@stub_github_repo") do
  Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
end
