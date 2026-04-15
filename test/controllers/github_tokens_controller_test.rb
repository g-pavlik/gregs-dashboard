require "test_helper"

class GithubTokensControllerTest < ActionDispatch::IntegrationTest
  include TestAccountHelper

  setup do
    login_as
    @account = current_account
    create_project(name: "Test", path: "/work/gregs-project-dashboard")

    # Stub resolve_github_username! to avoid real HTTP call
    @original_resolve = Account.instance_method(:resolve_github_username!)
    Account.define_method(:resolve_github_username!) { update!(github_username: "resolved-user"); "resolved-user" }
  end

  teardown do
    Account.define_method(:resolve_github_username!, @original_resolve) if @original_resolve
  end

  test "saves github token and resolves username" do
    @account.update!(github_username: "old-user")

    patch github_token_path, params: { github_token: "ghp_newtoken123" }

    assert_redirected_to root_path
    @account.reload
    assert_equal "ghp_newtoken123", @account.github_token
    assert_equal "resolved-user", @account.github_username
  end

  test "ignores masked placeholder value" do
    @account.update!(github_token: "original-token")

    patch github_token_path, params: { github_token: "••••••••" }

    assert_redirected_to root_path
    assert_equal "original-token", @account.reload.github_token
  end

  test "ignores blank token" do
    @account.update!(github_token: "original-token")

    patch github_token_path, params: { github_token: "" }

    assert_redirected_to root_path
    assert_equal "original-token", @account.reload.github_token
  end
end
