Feature: Dashboard
  The main dashboard displays a heading and provides access to settings
  via a drawer that opens and closes.

  Scenario: Dashboard shows heading
    When I visit the dashboard
    Then I should see "Dev Dashboard"

  Scenario: Settings cog icon is visible
    When I visit the dashboard
    Then I should see a settings button

  Scenario: Settings drawer is hidden on load
    When I visit the dashboard
    Then the settings drawer should not be visible

  Scenario: Clicking cog opens drawer
    When I visit the dashboard
    And I click the settings button
    Then the settings drawer should be visible

  Scenario: Clicking backdrop closes drawer
    When I visit the dashboard
    And I click the settings button
    Then the settings drawer should be visible
    When I click the drawer backdrop
    Then the settings drawer should not be visible
