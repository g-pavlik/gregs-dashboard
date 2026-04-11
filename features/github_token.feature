Feature: GitHub Token Settings
  Users can configure a GitHub personal access token in the settings
  drawer to enable API polling for PR and issue data.

  Scenario: GitHub token section visible in settings
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    Then I should see "GitHub Token"
    And I should see "Personal Access Token"

  Scenario: Save a GitHub token
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    And I fill in the GitHub token with "ghp_test123"
    And I click "Save Token"
    When I visit the dashboard
    And I click the settings button
    Then the GitHub token field should show a masked value

  Scenario: Shows connected username after token is saved
    Given a project exists
    And the account has a GitHub token with username "testuser"
    When I visit the dashboard
    And I click the settings button
    Then I should see "Connected as"
    And I should see "testuser"
