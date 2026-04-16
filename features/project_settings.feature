Feature: Project Settings
  Users can see their projects in the settings drawer.

  Scenario: Settings drawer shows project list
    Given a project exists
    When I visit the dashboard
    And I click the settings button
    Then I should see "Projects"
    And I should see "Test/project"
