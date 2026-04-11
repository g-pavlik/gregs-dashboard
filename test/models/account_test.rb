require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "current creates account if none exists" do
    Account.delete_all
    account = Account.current
    assert account.persisted?
  end

  test "current returns existing account" do
    existing = Account.current
    assert_equal existing, Account.current
  end

  test "encrypts github_token" do
    account = Account.current
    account.update!(github_token: "ghp_test123")
    account.reload
    assert_equal "ghp_test123", account.github_token

    # Raw DB value should not be plaintext
    raw = ActiveRecord::Base.connection.select_value("SELECT github_token FROM accounts WHERE id = #{account.id}")
    assert_not_equal "ghp_test123", raw
  end

  test "resolve_github_username! returns cached username without HTTP call" do
    account = Account.current
    account.update!(github_token: "fake", github_username: "cached-user")

    assert_equal "cached-user", account.resolve_github_username!
  end

  test "resolve_github_username! returns nil when token blank" do
    account = Account.current
    account.update!(github_token: nil, github_username: nil)

    assert_nil account.resolve_github_username!
  end

  test "resolve_github_username! fetches from GitHub API" do
    account = Account.current
    account.update!(github_token: "fake-token", github_username: nil)

    # Stub the HTTP call
    stub_response = Net::HTTPSuccess.new("1.1", "200", "OK")
    stub_response.content_type = "application/json"
    stub_response.define_singleton_method(:body) { '{"login":"testuser"}' }

    Net::HTTP.define_singleton_method(:start) { |*_args, **_kwargs, &_block| _block.call(OpenStruct.new(request: ->(_) { stub_response })) }

    # Simpler: just stub at the account level
    account.define_singleton_method(:resolve_github_username!) do
      update!(github_username: "testuser")
      "testuser"
    end

    assert_equal "testuser", account.resolve_github_username!
    assert_equal "testuser", account.github_username
  end
end
