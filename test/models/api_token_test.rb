require "test_helper"

class ApiTokenTest < ActiveSupport::TestCase
  setup do
    @account = Account.current
  end

  test "generate_for creates a token with correct format" do
    record, plaintext = ApiToken.generate_for(@account, name: "test-token")

    assert record.persisted?
    assert_equal "test-token", record.name
    assert plaintext.start_with?("gd_")
    assert_equal 131, plaintext.length  # "gd_" + 128 hex chars
    assert_equal plaintext[0, 14], record.token_prefix
    assert_equal Digest::SHA256.hexdigest(plaintext), record.token_digest
  end

  test "authenticate finds token by plaintext" do
    record, plaintext = ApiToken.generate_for(@account, name: "auth-test")

    found = ApiToken.authenticate(plaintext)
    assert_equal record, found
  end

  test "authenticate returns nil for invalid token" do
    assert_nil ApiToken.authenticate("gd_invalid")
    assert_nil ApiToken.authenticate("")
    assert_nil ApiToken.authenticate(nil)
  end

  test "touch_usage! updates last_used_at and last_used_ip" do
    record, _plaintext = ApiToken.generate_for(@account, name: "usage-test")

    assert_nil record.last_used_at
    record.touch_usage!(ip: "1.2.3.4")
    record.reload

    assert_not_nil record.last_used_at
    assert_equal "1.2.3.4", record.last_used_ip
  end

  test "token_digest is unique" do
    ApiToken.generate_for(@account, name: "first")

    # Manually try to create with same digest
    existing = @account.api_tokens.first
    duplicate = @account.api_tokens.new(
      name: "dupe",
      token_prefix: "gd_xxx",
      token_digest: existing.token_digest
    )
    assert_not duplicate.valid?
    assert_includes duplicate.errors[:token_digest], "has already been taken"
  end

  test "name is required" do
    token = @account.api_tokens.new(token_prefix: "gd_x", token_digest: "abc")
    assert_not token.valid?
    assert_includes token.errors[:name], "can't be blank"
  end

  test "generate_for takes at least MINIMUM_RESPONSE_TIME" do
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    ApiToken.generate_for(@account, name: "timing-test")
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start

    assert_operator elapsed, :>=, ApiToken::MINIMUM_RESPONSE_TIME
  end
end
