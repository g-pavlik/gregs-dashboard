Feature: Project Settings
  Users can configure project settings through the settings drawer.

  Scenario: Fill and save project settings
    When I visit the dashboard
    And I click the settings button
    And I fill in "Project Name" with "My Dashboard"
    And I fill in "Repository Path" with "/work/gregs-project-dashboard"
    And I fill in "Tmux Socket Path" with "/tmp/nix-flake-tmux/default"
    And I click "Save Settings"
    Then I should see "Work items will appear here"
    And the project should have name "My Dashboard"
    And the project should have path "/work/gregs-project-dashboard"
    And the project should have tmux socket path "/tmp/nix-flake-tmux/default"
    When I visit the dashboard
    And I click the settings button
    Then the "Project Name" field should contain "My Dashboard"
    And the "Repository Path" field should contain "/work/gregs-project-dashboard"
    And the "Tmux Socket Path" field should contain "/tmp/nix-flake-tmux/default"
