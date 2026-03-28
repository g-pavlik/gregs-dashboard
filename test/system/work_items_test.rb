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

  test "shows placeholder when no work items" do
    visit root_url
    assert_text "Work items will appear here"
    assert_no_selector "[data-testid='work-items-table']"
  end
end
