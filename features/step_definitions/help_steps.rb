Then("the help page should have at least {int} collapsible sections") do |count|
  assert_selector "details", minimum: count
end
