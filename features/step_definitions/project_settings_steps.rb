Then("the project should have name {string}") do |name|
  project = Project.first
  assert_equal name, project.name
end

Then("the project should have path {string}") do |path|
  project = Project.first
  assert_equal path, project.path
end

Then("the project should have tmux socket path {string}") do |path|
  project = Project.first
  assert_equal path, project.tmux_socket_path
end

Then("the {string} field should contain {string}") do |field, value|
  assert find_field(field).value == value, "Expected field '#{field}' to contain '#{value}'"
end
