When("I fill in the GitHub token with {string}") do |token|
  field = find("[data-testid='github-token-input']")
  field.set(token)
end

Then("the GitHub token field should show a masked value") do
  field = find("[data-testid='github-token-input']")
  assert_equal "password", field[:type]
  assert_equal "••••••••", field.value
end

Given("the account has a GitHub token with username {string}") do |username|
  @account ||= Account.current
  @account.update!(github_token: "ghp_fake", github_username: username)
end
