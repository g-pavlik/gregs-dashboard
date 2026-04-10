Feature: API Tokens
  Users can create and manage API tokens for push-based integrations.
  Tokens are shown once on creation and cannot be viewed again.

  Scenario: Create a token shows it immediately in the drawer
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    And I fill in "Token label" with "my-laptop"
    And I click "Create Token"
    Then I should see "my-laptop"
    And I should see a new token starting with "gd_"
    And I should see "Copy this token now"

  Scenario: Token disappears after closing and reopening the drawer
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    And I fill in "Token label" with "ephemeral-token"
    And I click "Create Token"
    Then I should see a new token starting with "gd_"
    When I click the drawer backdrop
    And I click the settings button
    Then I should see "ephemeral-token" in the token list
    But I should not see a new token display

  Scenario: Token list shows name and prefix
    Given a project exists
    And an API token "work-desktop" exists
    When I visit the dashboard
    And I click the settings button
    Then I should see "work-desktop" in the token list
    And I should see a token prefix starting with "gd_"

  Scenario: Revoke a token
    Given a project exists
    And an API token "old-token" exists
    When I visit the dashboard
    And I click the settings button
    Then I should see "old-token" in the token list
    When I click revoke on token "old-token"
    Then I should not see "old-token" in the token list
