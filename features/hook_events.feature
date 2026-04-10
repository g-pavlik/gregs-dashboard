Feature: Hook Events
  Users can view a log of recent push hook events to verify
  that gd-agent is working correctly.

  Scenario: Hook events page shows recent events
    Given a project exists
    And a hook event "tmux" with status "ok" and action "Set tmux session 'fhc-core' on master"
    When I visit the hook events page
    Then I should see "Hook Events"
    And I should see "tmux" in the events table
    And I should see "ok" in the events table
    And I should see "Set tmux session" in the events table

  Scenario: Hook events page shows empty state
    Given a project exists
    When I visit the hook events page
    Then I should see "No hook events yet"

  Scenario: Hook events page shows project not found events
    Given a project exists
    And a hook event "git" with status "not_found" and action "No project matching repo_path=/unknown"
    When I visit the hook events page
    Then I should see "not found" in the events table
    And I should see "No project matching" in the events table
