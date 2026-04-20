When("I visit the dashboard") do
  visit root_path
end

When("I visit {string}") do |path|
  visit path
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

When("I click {string}") do |label|
  click_on label
end

Given("a project exists") do
  @account = @test_account
  @project = @account.projects.create!(path: "/work/gregs-project-dashboard", github_repo: "Test/project", forge: "github")
end
