require "test_helper"

class ApiTokensControllerTest < ActionDispatch::IntegrationTest
  include TestAccountHelper

  setup do
    login_as
    @account = current_account
    create_project(name: "Test", path: "/work/gregs-project-dashboard")
  end

  test "create generates token and responds with turbo stream" do
    assert_difference "ApiToken.count", 1 do
      post api_tokens_path, params: { api_token: { name: "my-laptop" } }, as: :turbo_stream
    end

    assert_response :success
    assert_includes response.body, "token-section"
    assert_includes response.body, "gd_"
    assert_includes response.body, "my-laptop"
  end

  test "create with html format redirects" do
    assert_difference "ApiToken.count", 1 do
      post api_tokens_path, params: { api_token: { name: "my-laptop" } }
    end

    assert_redirected_to root_path
  end

  test "destroy revokes token and responds with turbo stream" do
    record, _token = ApiToken.generate_for(@account, name: "to-delete")

    assert_difference "ApiToken.count", -1 do
      delete api_token_path(record), as: :turbo_stream
    end

    assert_response :success
    assert_includes response.body, "token-section"
  end
end
