require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  include TestAccountHelper

  test "valid with github_repo" do
    project = current_account.projects.new(github_repo: "Org/repo")
    assert project.valid?
  end

  test "find_or_create_from_hook creates project from remote" do
    project = Project.find_or_create_from_hook(
      account: current_account,
      repo_path: "/work/my-repo",
      remote_url: "git@github.com:Org/my-repo.git"
    )

    assert project.persisted?
    assert_equal "Org/my-repo", project.github_repo
    assert_equal "/work/my-repo", project.path
    assert_equal "Org/my-repo", project.name  # derived from github_repo
    assert_equal "main", project.main_branch
    assert project.visible?
  end

  test "find_or_create_from_hook finds existing project by github_repo" do
    existing = create_project(path: "/work/existing", github_repo: "Org/existing")

    project = Project.find_or_create_from_hook(
      account: current_account,
      repo_path: "/work/existing",
      remote_url: "git@github.com:Org/existing.git"
    )

    assert_equal existing.id, project.id
  end

  test "find_or_create_from_hook returns nil without remote" do
    project = Project.find_or_create_from_hook(
      account: current_account,
      repo_path: "/work/local-only"
    )

    assert_nil project
  end

  test "find_or_create_from_hook fills in missing path" do
    existing = create_project(github_repo: "Org/no-path")
    assert_nil existing.path

    project = Project.find_or_create_from_hook(
      account: current_account,
      repo_path: "/work/no-path",
      remote_url: "git@github.com:Org/no-path.git"
    )

    assert_equal "/work/no-path", project.reload.path
  end

  test "extract_repo_id parses GitHub SSH URLs" do
    assert_equal "Org/repo", Project.extract_repo_id("git@github.com:Org/repo.git")
  end

  test "extract_repo_id parses GitHub HTTPS URLs" do
    assert_equal "Org/repo", Project.extract_repo_id("https://github.com/Org/repo.git")
  end

  test "extract_repo_id parses GitLab SSH URLs" do
    assert_equal "Org/repo", Project.extract_repo_id("git@gitlab.com:Org/repo.git")
  end

  test "extract_forge detects github" do
    assert_equal "github", Project.extract_forge("git@github.com:Org/repo.git")
  end

  test "extract_forge detects gitlab" do
    assert_equal "gitlab", Project.extract_forge("git@gitlab.com:Org/repo.git")
  end

  test "extract_forge returns nil for unknown host" do
    assert_nil Project.extract_forge("git@bitbucket.org:Org/repo.git")
  end

  test "find_or_create_from_hook sets forge" do
    project = Project.find_or_create_from_hook(
      account: current_account,
      remote_url: "git@gitlab.com:Org/gl-repo.git"
    )
    assert_equal "gitlab", project.forge
    assert project.gitlab?
  end

  test "generate_webhook_secret! creates a 64-char hex secret" do
    project = create_project(path: "/work/test", github_repo: "Org/test")
    assert_nil project.webhook_secret

    project.generate_webhook_secret!
    assert_equal 64, project.webhook_secret.length
    assert_match(/\A[0-9a-f]+\z/, project.webhook_secret)
  end

  test "verify_webhook_signature validates HMAC-SHA256" do
    project = create_project(path: "/work/test", github_repo: "Org/test", webhook_secret: "mysecret")
    body = '{"action":"opened"}'
    sig = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', 'mysecret', body)}"

    assert project.verify_webhook_signature(body, sig)
    assert_not project.verify_webhook_signature(body, "sha256=invalid")
    assert_not project.verify_webhook_signature("tampered", sig)
  end

  test "verify_webhook_signature returns false when secret blank" do
    project = create_project(path: "/work/test", github_repo: "Org/test")
    assert_not project.verify_webhook_signature("body", "sha256=abc")
  end
end
