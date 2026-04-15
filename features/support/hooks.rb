Before do
  @original_sync_all_perform = SyncAllJob.instance_method(:perform)
  SyncAllJob.define_method(:perform) { |_project| }

  # Stub GitHub username resolution to avoid real HTTP calls
  @original_resolve_username = Account.instance_method(:resolve_github_username!)
  Account.define_method(:resolve_github_username!) { github_username }

  # Log in via OmniAuth mock
  @test_account = Account.find_or_create_by!(github_uid: "cucumber-uid") do |a|
    a.github_username = "testuser"
  end
  OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
    uid: @test_account.github_uid,
    info: { nickname: @test_account.github_username, image: nil },
    credentials: { token: "fake" }
  )
  visit "/auth/github/callback"
end

After do
  SyncAllJob.define_method(:perform, @original_sync_all_perform) if @original_sync_all_perform
  Account.define_method(:resolve_github_username!, @original_resolve_username) if @original_resolve_username
end

Before("@stub_github_repo") do
  @original_github_repo = Project.instance_method(:github_repo)
  Project.define_method(:github_repo) { "testowner/testrepo" }
end

After("@stub_github_repo") do
  Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
end
