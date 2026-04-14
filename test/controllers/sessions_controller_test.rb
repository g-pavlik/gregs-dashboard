require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    OmniAuth.config.test_mode = true
    # Disable dev bypass so we test real OAuth flow
    @original_bypass = ApplicationController.instance_method(:dev_bypass?)
    ApplicationController.define_method(:dev_bypass?) { false }
  end

  teardown do
    OmniAuth.config.mock_auth[:github] = nil
    ApplicationController.define_method(:dev_bypass?, @original_bypass)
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
end
