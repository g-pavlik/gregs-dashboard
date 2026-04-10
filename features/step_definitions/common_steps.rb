When("I visit the dashboard") do
  visit root_path
end

Then("I should see {string}") do |text|
  assert_text text
end

Then("I should not see {string}") do |text|
  assert_no_text text
end

When("I fill in {string} with {string}") do |field, value|
  fill_in field, with: value
end

When("I click {string}") do |button_text|
  click_button button_text
end

Given("a project exists") do
  @account = Account.current
  @project = @account.projects.create!(name: "Test", path: "/work/gregs-project-dashboard")
end
