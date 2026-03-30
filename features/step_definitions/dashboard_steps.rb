Then("I should see a settings button") do
  assert_selector "button[aria-label='Settings']"
end

Then("the settings drawer should not be visible") do
  assert_no_selector "h2", text: "Settings"
end

Then("the settings drawer should be visible") do
  assert_selector "h2", text: "Settings"
end

When("I click the settings button") do
  find("button[aria-label='Settings']").click
end

When("I click the drawer backdrop") do
  find("[data-drawer-target='backdrop']", visible: true).click
end
