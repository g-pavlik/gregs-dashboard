require "application_system_test_case"

class WorkItemsTest < ApplicationSystemTestCase
  test "displays prioritized and unprioritized sections" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(
      branch_name: "42-user-auth",
      title: "User Auth",
      gh_pr_number: 10,
      gh_pr_state: "open",
      gh_pr_review_decision: "approved",
      gh_issue_number: 42,
      gh_issue_state: "open",
      priority_position: 1
    )

    project.work_items.create!(
      branch_name: "feature-dashboard",
      title: "Feature Dashboard",
      worktree_path: "/work/feature-dashboard"
    )

    visit root_url

    assert_selector "[data-testid='prioritized-heading']", text: "Prioritized"
    assert_selector "[data-testid='unprioritized-heading']", text: "Unprioritized"

    assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: 1
    assert_selector "[data-testid='unprioritized-list'] [data-testid='work-item-row']", count: 1

    assert_text "User Auth"
    assert_text "42-user-auth"
    assert_text "#10"
    assert_text "#42"

    assert_text "Feature Dashboard"
    assert_text "feature-dashboard"

    within "[data-testid='prioritized-list']" do
      assert_selector "button[data-action='click->sortable#demote']", count: 1
    end

    within "[data-testid='unprioritized-list']" do
      assert_selector "button[data-action='click->sortable#promote']", count: 1
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "prioritized rows have move up/down and demote buttons" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "First", priority_position: 1)
    project.work_items.create!(title: "Second", priority_position: 2)
    project.work_items.create!(title: "Third", priority_position: 3)

    visit root_url

    within "[data-testid='prioritized-list']" do
      assert_selector "button[data-action='click->sortable#moveUp']", count: 3
      assert_selector "button[data-action='click->sortable#moveDown']", count: 3
      assert_selector "button[data-action='click->sortable#demote']", count: 3
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "unprioritized rows have promote button but no move up/down" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Unranked One")
    project.work_items.create!(title: "Unranked Two")

    visit root_url

    within "[data-testid='unprioritized-list']" do
      assert_selector "button[data-action='click->sortable#promote']", count: 2
      assert_no_selector "button[data-action='click->sortable#moveUp']"
      assert_no_selector "button[data-action='click->sortable#moveDown']"
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "move down reorders prioritized items" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Alpha", priority_position: 1)
    project.work_items.create!(title: "Beta", priority_position: 2)

    visit root_url

    within "[data-testid='prioritized-list']" do
      rows = all("[data-testid='work-item-row']")
      assert_equal "Alpha", rows[0].text.split("\n").find { |t| t.match?(/Alpha|Beta/) }

      # Click move-down on the first row
      rows[0].find("button[data-action='click->sortable#moveDown']").click

      rows = all("[data-testid='work-item-row']")
      assert_equal "Beta", rows[0].text.split("\n").find { |t| t.match?(/Alpha|Beta/) }
      assert_equal "Alpha", rows[1].text.split("\n").find { |t| t.match?(/Alpha|Beta/) }
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "move up reorders prioritized items" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Alpha", priority_position: 1)
    project.work_items.create!(title: "Beta", priority_position: 2)

    visit root_url

    within "[data-testid='prioritized-list']" do
      rows = all("[data-testid='work-item-row']")

      # Click move-up on the second row
      rows[1].find("button[data-action='click->sortable#moveUp']").click

      rows = all("[data-testid='work-item-row']")
      assert_equal "Beta", rows[0].text.split("\n").find { |t| t.match?(/Alpha|Beta/) }
      assert_equal "Alpha", rows[1].text.split("\n").find { |t| t.match?(/Alpha|Beta/) }
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "promote moves item to prioritized list" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Prioritized Item", priority_position: 1)
    project.work_items.create!(title: "Unranked Item")

    visit root_url

    assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: 1
    assert_selector "[data-testid='unprioritized-list'] [data-testid='work-item-row']", count: 1

    within "[data-testid='unprioritized-list']" do
      find("button[data-action='click->sortable#promote']").click
    end

    assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: 2
    assert_selector "[data-testid='unprioritized-list'] [data-testid='work-item-row']", count: 0
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "demote moves item to unprioritized list" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Only Prioritized", priority_position: 1)

    visit root_url

    assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: 1

    within "[data-testid='prioritized-list']" do
      find("button[data-action='click->sortable#demote']").click
    end

    assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: 0
    assert_selector "[data-testid='unprioritized-list'] [data-testid='work-item-row']", count: 1
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "stacked items render indented under parent" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    parent_item = project.work_items.create!(
      title: "Parent Feature",
      branch_name: "feature-main",
      priority_position: 1
    )
    project.work_items.create!(
      title: "Child Feature",
      branch_name: "feature-sub",
      parent: parent_item,
      priority_position: nil
    )

    visit root_url

    # Child should appear with stack indicator
    assert_selector "[data-testid='stack-indicator']", text: "↳"

    # Child row should not have data-id (not sortable independently)
    child_row = find("[data-testid='stack-indicator']").ancestor("tr")
    assert_nil child_row[:"data-id"], "Child row should not have data-id attribute"

    # Child row should not have drag handle or action buttons
    within child_row do
      assert_no_selector "[data-drag-handle]"
      assert_no_selector "button[data-action='click->sortable#moveUp']"
      assert_no_selector "button[data-action='click->sortable#moveDown']"
      assert_no_selector "button[data-action='click->sortable#promote']"
      assert_no_selector "button[data-action='click->sortable#demote']"
    end

    # Parent should still have controls
    parent_row = find("tr[data-id='#{parent_item.id}']")
    within parent_row do
      assert_selector "[data-drag-handle]"
    end
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "PR and issue numbers are clickable GitHub links" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    original_github_repo = Project.instance_method(:github_repo)
    Project.define_method(:github_repo) { "testowner/testrepo" }

    project.work_items.create!(
      title: "Linked Item",
      branch_name: "feat-links",
      gh_pr_number: 10,
      gh_pr_state: "open",
      gh_issue_number: 42,
      gh_issue_state: "open",
      priority_position: 1
    )

    visit root_url

    pr_link = find("[data-testid='pr-link']")
    assert_equal "https://github.com/testowner/testrepo/pull/10", pr_link[:href]
    assert_equal "_blank", pr_link[:target]

    issue_link = find("[data-testid='issue-link']")
    assert_equal "https://github.com/testowner/testrepo/issues/42", issue_link[:href]
    assert_equal "_blank", issue_link[:target]
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
    Project.define_method(:github_repo, original_github_repo) if original_github_repo
  end

  test "inline edit: click title shows input with current title" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(title: "Editable Title", priority_position: 1)

    visit root_url

    find("span[data-inline-edit-target='display']", text: "Editable Title").click

    input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
    assert_equal "Editable Title", input.value
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "inline edit: type new title and press Enter saves it" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    item = project.work_items.create!(title: "Old Title", priority_position: 1)

    visit root_url

    find("span[data-inline-edit-target='display']", text: "Old Title").click

    input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
    input.send_keys([:control, "a"], "New Title", :enter)

    assert_selector "span[data-inline-edit-target='display']", text: "New Title"
    assert_no_selector "input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']"

    # Wait for async PATCH to complete
    assert_selector "[data-inline-edit-saved]"

    assert_equal "New Title", item.reload.title
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "inline edit: press Escape restores original title" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    item = project.work_items.create!(title: "Keep This Title", priority_position: 1)

    visit root_url

    find("span[data-inline-edit-target='display']", text: "Keep This Title").click

    input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
    input.send_keys([:control, "a"], "Changed Title", :escape)

    assert_selector "span[data-inline-edit-target='display']", text: "Keep This Title"
    assert_no_selector "input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']"

    assert_equal "Keep This Title", item.reload.title
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "shows placeholder when no work items" do
    visit root_url
    assert_text "Work items will appear here"
    assert_no_selector "[data-testid='work-items-table']"
  end
end
