Given("a hook event {string} with status {string} and action {string}") do |hook_type, status, action|
  @account ||= Account.current
  HookEvent.create!(
    account: @account,
    project: @project,
    hook_type: hook_type,
    status: status,
    actions: [action].to_json,
    source_ip: "127.0.0.1"
  )
end

When("I visit the hook events page") do
  visit hook_events_path
end

Then("I should see {string} in the events table") do |text|
  within "[data-testid='hook-events-table']" do
    assert_text text
  end
end
