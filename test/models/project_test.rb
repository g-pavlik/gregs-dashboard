require "test_helper"

class ProjectTest < ActiveSupport::TestCase
  include TestAccountHelper

  test "requires name" do
    project = Account.current.projects.new(path: "/work/test")
    assert_not project.valid?
    assert_includes project.errors[:name], "can't be blank"
  end

  test "requires path" do
    project = Account.current.projects.new(name: "Test")
    assert_not project.valid?
    assert_includes project.errors[:path], "can't be blank"
  end

  test "valid with name and path" do
    project = Account.current.projects.new(name: "Test", path: "/work/test")
    assert project.valid?
  end

  test "current returns first or initializes with defaults" do
    assert_equal 0, Project.count
    project = Project.current
    assert_equal "My Project", project.name
    assert project.new_record?
  end

  test "current returns existing project" do
    create_project(name: "Existing", path: "/work/existing")
    project = Project.current
    assert_equal "Existing", project.name
    assert_not project.new_record?
  end

  test "main_branch detects from git repo" do
    project = Account.current.projects.new(name: "Test", path: "/work/gregs-project-dashboard")
    assert_includes %w[main master], project.main_branch
  end

  test "main_branch returns nil for blank path" do
    project = Account.current.projects.new(name: "Test", path: "")
    assert_nil project.main_branch
  end

  test "generate_webhook_secret! creates a 64-char hex secret" do
    project = create_project(name: "Test", path: "/work/test")
    assert_nil project.webhook_secret

    project.generate_webhook_secret!
    assert_equal 64, project.webhook_secret.length
    assert_match(/\A[0-9a-f]+\z/, project.webhook_secret)
  end

  test "verify_webhook_signature validates HMAC-SHA256" do
    project = create_project(name: "Test", path: "/work/test", webhook_secret: "mysecret")
    body = '{"action":"opened"}'
    sig = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', 'mysecret', body)}"

    assert project.verify_webhook_signature(body, sig)
    assert_not project.verify_webhook_signature(body, "sha256=invalid")
    assert_not project.verify_webhook_signature("tampered", sig)
  end

  test "verify_webhook_signature returns false when secret blank" do
    project = create_project(name: "Test", path: "/work/test")
    assert_not project.verify_webhook_signature("body", "sha256=abc")
  end
end
