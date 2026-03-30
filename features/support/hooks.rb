Before do
  @original_sync_all_perform = SyncAllJob.instance_method(:perform)
  SyncAllJob.define_method(:perform) { |_project| }
end

After do
  SyncAllJob.define_method(:perform, @original_sync_all_perform) if @original_sync_all_perform
end

Before("@dangling_sessions") do
  @original_dangling_perform = DanglingSessionsJob.instance_method(:perform)
end

After("@dangling_sessions") do
  DanglingSessionsJob.define_method(:perform, @original_dangling_perform) if @original_dangling_perform
end

Before("@stub_github_repo") do
  @original_github_repo = Project.instance_method(:github_repo)
  Project.define_method(:github_repo) { "testowner/testrepo" }
end

After("@stub_github_repo") do
  Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
end
