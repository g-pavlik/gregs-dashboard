Given("an API token {string} exists") do |name|
  @account ||= Account.current
  ApiToken.generate_for(@account, name: name)
end

Then("I should see a new token starting with {string}") do |prefix|
  assert_selector "[data-testid='token-value']", text: /\A#{Regexp.escape(prefix)}/
end

Then("I should not see a new token display") do
  assert_no_selector "[data-testid='new-token-display']"
end

Then("I should see {string} in the token list") do |text|
  within "[data-testid='token-list']" do
    assert_text text
  end
end

Then("I should not see {string} in the token list") do |text|
  assert_no_selector "[data-testid='token-list']", text: text
end

Then("I should see a token prefix starting with {string}") do |prefix|
  within "[data-testid='token-list']" do
    assert_text(/#{Regexp.escape(prefix)}/)
  end
end

When("I click revoke on token {string}") do |name|
  within "[data-testid='token-list']" do
    row = find("tr", text: name)
    accept_confirm do
      within(row) { click_button "Revoke" }
    end
  end
end
