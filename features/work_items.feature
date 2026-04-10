Feature: Work Items
  The dashboard displays work items in prioritized and unprioritized sections
  with controls for reordering, promoting, demoting, and inline editing.

  Scenario: Displays prioritized and unprioritized sections with correct counts
    Given a project exists
    And a prioritized work item "User Auth" with branch "42-user-auth" and PR 10 and issue 42
    And an unprioritized work item "Feature Dashboard" with branch "feature-dashboard"
    When I visit the dashboard
    Then I should see "Prioritized"
    And I should see "Unprioritized"
    And the prioritized list should have 1 work item
    And the unprioritized list should have 1 work item
    And I should see "User Auth"
    And I should see "42-user-auth"
    And I should see "#10"
    And I should see "#42"
    And I should see "Feature Dashboard"
    And I should see "feature-dashboard"

  Scenario: Prioritized rows have move up/down and demote buttons
    Given a project exists
    And a prioritized work item "First" at position 1
    And a prioritized work item "Second" at position 2
    And a prioritized work item "Third" at position 3
    When I visit the dashboard
    Then the prioritized list should have 3 move up buttons
    And the prioritized list should have 3 move down buttons
    And the prioritized list should have 3 demote buttons

  Scenario: Unprioritized rows have promote but no move up/down
    Given a project exists
    And an unprioritized work item "Unranked One"
    And an unprioritized work item "Unranked Two"
    When I visit the dashboard
    Then the unprioritized list should have 2 promote buttons
    And the unprioritized list should have no move up buttons
    And the unprioritized list should have no move down buttons

  Scenario: Move down reorders prioritized items
    Given a project exists
    And a prioritized work item "Alpha" at position 1
    And a prioritized work item "Beta" at position 2
    When I visit the dashboard
    And I click move down on the first prioritized item
    Then "Beta" should appear before "Alpha" in the prioritized list

  Scenario: Move up reorders prioritized items
    Given a project exists
    And a prioritized work item "Alpha" at position 1
    And a prioritized work item "Beta" at position 2
    When I visit the dashboard
    And I click move up on the second prioritized item
    Then "Beta" should appear before "Alpha" in the prioritized list

  Scenario: Promote moves item to prioritized list
    Given a project exists
    And a prioritized work item "Prioritized Item" at position 1
    And an unprioritized work item "Unranked Item"
    When I visit the dashboard
    Then the prioritized list should have 1 work item
    And the unprioritized list should have 1 work item
    When I click promote on the first unprioritized item
    Then the prioritized list should have 2 work items
    And the unprioritized list should have 0 work items

  Scenario: Demote moves item to unprioritized list
    Given a project exists
    And a prioritized work item "Only Prioritized" at position 1
    When I visit the dashboard
    Then the prioritized list should have 1 work item
    When I click demote on the first prioritized item
    Then the unprioritized list should have 1 work item
    And the prioritized list should have 0 work items

  @tmux_sessions
  Scenario: Demote moves item to bottom of prioritized list when tmux session active
    Given a project exists
    And a prioritized work item "Alpha" with branch "alpha-branch" at position 1
    And a prioritized work item "Beta" at position 2
    And tmux sessions are active for "Alpha"
    When I visit the dashboard
    And I click demote on the first prioritized item
    Then "Beta" should appear before "Alpha" in the prioritized list
    And the prioritized list should have 2 work items

  Scenario: Stacked items are indented with no sort controls on children
    Given a project exists
    And a prioritized work item "Parent Feature" with branch "feature-main" at position 1
    And a child work item "Child Feature" with branch "feature-sub" under "Parent Feature"
    When I visit the dashboard
    Then I should see a stack indicator "↳"
    And the child row should not have sort controls
    And the parent row should have a drag handle

  Scenario: Fold toggle hides excess stack children
    Given a project exists
    And a prioritized work item "Stack Root" with branch "stack-root" at position 1
    And a child work item "Child One" with branch "child-one" under "Stack Root"
    And a child work item "Child Two" with branch "child-two" under "Child One"
    When I visit the dashboard
    Then I should see "Child One"
    And I should see "Child Two"
    When I click the fold toggle
    Then I should not see "Child Two"
    And I should see "Child One"
    When I click the fold toggle
    Then I should see "Child Two"

  @stub_github_repo
  Scenario: PR and issue numbers link to GitHub
    Given a project exists
    And a prioritized work item "Linked Item" with branch "feat-links" and PR 10 and issue 42
    When I visit the dashboard
    Then the PR link should point to "https://github.com/testowner/testrepo/pull/10"
    And the issue link should point to "https://github.com/testowner/testrepo/issues/42"

  Scenario: Inline edit shows input when title is clicked
    Given a project exists
    And a prioritized work item "Editable Title" at position 1
    When I visit the dashboard
    And I click on the title "Editable Title"
    Then I should see an inline edit input with value "Editable Title"

  Scenario: Inline edit saves on Enter
    Given a project exists
    And a prioritized work item "Old Title" at position 1
    When I visit the dashboard
    And I click on the title "Old Title"
    And I clear the input and type "New Title" and press Enter
    Then I should see "New Title" as the displayed title
    And the work item title should be "New Title" in the database

  Scenario: Inline edit cancels on Escape
    Given a project exists
    And a prioritized work item "Keep This Title" at position 1
    When I visit the dashboard
    And I click on the title "Keep This Title"
    And I clear the input and type "Changed Title" and press Escape
    Then I should see "Keep This Title" as the displayed title
    And the work item title should be "Keep This Title" in the database

  Scenario: Status shows "Merged" for merged PR
    Given a project exists
    And a prioritized work item "Done Task" with PR state "merged" at position 1
    When I visit the dashboard
    Then I should see status "Merged" for "Done Task"

  Scenario: Status shows "Closed" for closed PR
    Given a project exists
    And a prioritized work item "Abandoned" with PR state "closed" at position 1
    When I visit the dashboard
    Then I should see status "Closed" for "Abandoned"

  Scenario: Status shows "Closed" for closed issue without PR
    Given a project exists
    And an unprioritized work item "Resolved Issue" with issue state "closed"
    When I visit the dashboard
    Then I should see status "Closed" for "Resolved Issue"

  Scenario: Status shows "PR Open" for open PR
    Given a project exists
    And a prioritized work item "In Review" with branch "feat-review" and PR 5 and issue 10
    When I visit the dashboard
    Then I should see status "PR Open" for "In Review"

  Scenario: Status shows "In Progress" for open issue without PR
    Given a project exists
    And an unprioritized work item "Active Issue" with issue state "open"
    When I visit the dashboard
    Then I should see status "In Progress" for "Active Issue"

  Scenario: Status shows "Branch" for branch-only item
    Given a project exists
    And an unprioritized work item "Local Work" with branch "local-branch"
    When I visit the dashboard
    Then I should see status "Branch" for "Local Work"

  Scenario: Status shows dash for item with no branch, PR, or issue
    Given a project exists
    And an unprioritized work item "Bare Item"
    When I visit the dashboard
    Then I should see status "—" for "Bare Item"

  Scenario: Unranked items sort by importance score descending
    Given a project exists
    And an unprioritized work item "Branch Only" with branch "feat-a"
    And an unprioritized work item "Has PR" with branch "feat-b" and PR number 5
    And an unprioritized work item "Has Worktree" with branch "feat-c" and worktree "/work/feat-c"
    When I visit the dashboard
    Then "Has PR" should appear before "Has Worktree" in the unprioritized list
    And "Has Worktree" should appear before "Branch Only" in the unprioritized list

  Scenario: Pagination appears when more than 5 unranked items
    Given a project exists
    And an unprioritized work item "Item 1"
    And an unprioritized work item "Item 2"
    And an unprioritized work item "Item 3"
    And an unprioritized work item "Item 4"
    And an unprioritized work item "Item 5"
    And an unprioritized work item "Item 6"
    When I visit the dashboard
    Then I should see pagination
    And the unprioritized list should have 5 work items

  Scenario: Pagination hidden when 5 or fewer unranked items
    Given a project exists
    And an unprioritized work item "Item 1"
    And an unprioritized work item "Item 2"
    And an unprioritized work item "Item 3"
    When I visit the dashboard
    Then I should not see pagination

  Scenario: Clicking Next shows next page of unranked items
    Given a project exists
    And an unprioritized work item "Item 1"
    And an unprioritized work item "Item 2"
    And an unprioritized work item "Item 3"
    And an unprioritized work item "Item 4"
    And an unprioritized work item "Item 5"
    And an unprioritized work item "Item 6"
    When I visit the dashboard
    Then I should not see "Item 1"
    When I click next page
    Then I should see "Item 1"
    And the unprioritized list should have 1 work item

  Scenario: Pagination only reloads unranked section
    Given a project exists
    And a prioritized work item "Ranked Item" at position 1
    And an unprioritized work item "Item 1"
    And an unprioritized work item "Item 2"
    And an unprioritized work item "Item 3"
    And an unprioritized work item "Item 4"
    And an unprioritized work item "Item 5"
    And an unprioritized work item "Item 6"
    When I visit the dashboard
    Then the prioritized list should have 1 work item
    When I click next page
    Then the prioritized list should have 1 work item

  Scenario: Shows placeholder when no work items
    When I visit the dashboard
    Then I should see "Work items will appear here"
    And I should not see a work items table
