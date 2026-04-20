Feature: Help and Assumptions Page
  The /help page documents the dashboard's opinionated behaviour so users
  understand why branches auto-link to issues, how stacks are detected, etc.

  Scenario: Help page renders without error
    When I visit "/help"
    Then I should see "Help & Assumptions"
    And I should see "How work items are created"
    And I should see "How stacks work"
    And I should see "How forges connect"

  Scenario: Help page has collapsible sections
    When I visit "/help"
    Then the help page should have at least 5 collapsible sections

  Scenario: Help link is reachable from the settings drawer
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    And I click "Help & Assumptions"
    Then I should see "Help & Assumptions"
    And I should see "How priority and ranking work"
