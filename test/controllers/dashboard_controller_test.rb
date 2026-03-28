require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "GET / returns 200" do
    get root_url
    assert_response :success
  end

  test "response contains dashboard heading in header" do
    get root_url
    assert_select "header", /Dev Dashboard/
  end

  test "page includes ActionCable meta tag" do
    get root_url
    assert_select "meta[name='action-cable-url']"
  end

  test "page includes stimulus_reflex in importmap" do
    get root_url
    assert_match %r{stimulus_reflex}, response.body
  end

  test "shows placeholder when no project configured" do
    get root_url
    assert_select "p", "Work items will appear here"
  end

  test "displays work items in two sections" do
    project = Project.create!(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    project.work_items.create!(branch_name: "feature-test", title: "Feature Test", priority_position: 1)
    project.work_items.create!(branch_name: "42-fix-bug", title: "Fix Bug", gh_pr_number: 10, gh_pr_state: "open")

    get root_url

    assert_response :success
    assert_select "[data-testid='work-items-table']"
    assert_select "[data-testid='prioritized-list'] [data-testid='work-item-row']", 1
    assert_select "[data-testid='unprioritized-list'] [data-testid='work-item-row']", 1
    assert_select "td", /Feature Test/
    assert_select "td", /Fix Bug/
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end
end
