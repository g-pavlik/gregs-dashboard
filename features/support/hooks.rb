Before do
  @original_sync_all_perform = SyncAllJob.instance_method(:perform)
  SyncAllJob.define_method(:perform) { |_project| }
end

After do
  SyncAllJob.define_method(:perform, @original_sync_all_perform) if @original_sync_all_perform
end

Before("@dangling_sessions") do
  @original_tmux_perform = TmuxSyncJob.instance_method(:perform)
  @original_tmux_sessions = TmuxSyncJob.instance_method(:tmux_sessions)
end

After("@dangling_sessions") do
  TmuxSyncJob.define_method(:perform, @original_tmux_perform) if @original_tmux_perform
  TmuxSyncJob.define_method(:tmux_sessions, @original_tmux_sessions) if @original_tmux_sessions
end

Before("@stub_github_repo") do
  @original_github_repo = Project.instance_method(:github_repo)
  Project.define_method(:github_repo) { "testowner/testrepo" }
end

After("@stub_github_repo") do
  Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
end
