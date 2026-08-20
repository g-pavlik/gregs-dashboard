require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    OmniAuth.config.test_mode = true
    # Disable login bypass so we test real OAuth flow
    @original_bypass = ApplicationController.instance_method(:login_bypass?)
    ApplicationController.define_method(:login_bypass?) { false }
  end

  teardown do
    OmniAuth.config.mock_auth[:github] = nil
    OmniAuth.config.mock_auth[:gitlab] = nil
    ApplicationController.define_method(:login_bypass?, @original_bypass)
  end

  test "creates account and logs in for allowed user" do
    mock_github_auth(uid: "12345", nickname: "g-pavlik", image: "https://avatars.githubusercontent.com/u/12345")

    assert_difference "Account.count", 1 do
      post "/auth/github"
      follow_redirect!
    end

    assert_redirected_to root_path
    account = Account.find_by(github_uid: "12345")
    assert_equal "g-pavlik", account.github_username
  end

  test "rejects user not in allowlist" do
    mock_github_auth(uid: "99999", nickname: "random-person")

    assert_no_difference "Account.count" do
      post "/auth/github"
      follow_redirect!
    end

    assert_redirected_to root_path
  end

  test "logs in existing account" do
    Account.create!(github_uid: "12345", github_username: "g-pavlik")
    mock_github_auth(uid: "12345", nickname: "g-pavlik", image: "https://example.com/avatar.png")

    assert_no_difference "Account.count" do
      post "/auth/github"
      follow_redirect!
    end

    assert_redirected_to root_path
  end

  test "logout clears session" do
    mock_github_auth(uid: "12345", nickname: "g-pavlik")
    post "/auth/github"
    follow_redirect!

    delete "/logout"
    assert_redirected_to root_path
  end

  test "login page renders" do
    get "/login"
    assert_response :success
    assert_select "span", "Sign in with GitHub"
    assert_select "span", "Sign in with GitLab"
  end

  test "gitlab: creates account and logs in for allowed user" do
    mock_gitlab_auth(uid: "gl-7777", nickname: "pr0d1r2", image: "https://gitlab.com/uploads/x.png")

    assert_difference "Account.count", 1 do
      post "/auth/gitlab"
      follow_redirect!
    end

    assert_redirected_to root_path
    account = Account.find_by(gitlab_uid: "gl-7777")
    assert_equal "pr0d1r2", account.gitlab_username
    assert_equal "https://gitlab.com/uploads/x.png", account.gitlab_avatar_url
  end

  test "gitlab: rejects user not in allowlist" do
    mock_gitlab_auth(uid: "gl-9999", nickname: "random-person")

    assert_no_difference "Account.count" do
      post "/auth/gitlab"
      follow_redirect!
    end

    assert_redirected_to root_path
  end

  test "gitlab: logs in existing account" do
    Account.create!(gitlab_uid: "gl-7777", gitlab_username: "pr0d1r2")
    mock_gitlab_auth(uid: "gl-7777", nickname: "pr0d1r2")

    assert_no_difference "Account.count" do
      post "/auth/gitlab"
      follow_redirect!
    end

    assert_redirected_to root_path
  end

  test "gitlab: falls back to info.username when nickname missing" do
    OmniAuth.config.mock_auth[:gitlab] = OmniAuth::AuthHash.new(
      provider: "gitlab",
      uid: "gl-5555",
      info: { username: "pr0d1r2" },
      credentials: { token: "fake" }
    )

    assert_difference "Account.count", 1 do
      post "/auth/gitlab"
      follow_redirect!
    end

    assert_equal "pr0d1r2", Account.find_by(gitlab_uid: "gl-5555").gitlab_username
  end

  private

  def mock_github_auth(uid:, nickname:, image: nil)
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github",
      uid: uid,
      info: { nickname: nickname, image: image },
      credentials: { token: "fake" }
    )
  end

  def mock_gitlab_auth(uid:, nickname:, image: nil)
    OmniAuth.config.mock_auth[:gitlab] = OmniAuth::AuthHash.new(
      provider: "gitlab",
      uid: uid,
      info: { nickname: nickname, image: image },
      credentials: { token: "fake" }
    )
  end
end

class LoginBypassTest < ActiveSupport::TestCase
  test "GD_LOCAL bypasses login even in production" do
    controller = ApplicationController.new
    Rails.env.singleton_class.define_method(:production?) { true }

    assert_not controller.send(:login_bypass?)
    ENV["GD_LOCAL"] = "1"
    assert controller.send(:login_bypass?)
  ensure
    Rails.env.singleton_class.remove_method(:production?)
    ENV.delete("GD_LOCAL")
  end
end
