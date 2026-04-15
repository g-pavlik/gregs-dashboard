require "test_helper"

class UnrankedItemsControllerTest < ActionDispatch::IntegrationTest
  include WorkItemTestHelper

  setup do
    login_as
    @project = create_project(name: "Test", path: "/work/gregs-project-dashboard")
  end

  test "redirects to root when accessed directly" do
    get unranked_items_url
    assert_redirected_to root_path
  end

  test "GET /unranked_items returns unranked work items" do
    create_work_item_with_branch(project: @project, branch_name: "ranked", title: "Ranked", priority_position: 1)
    create_work_item_with_branch(project: @project, branch_name: "unranked", title: "Unranked")

    get unranked_items_url, headers: { "Turbo-Frame" => "unranked_items" }
    assert_response :success
    assert_select "[data-testid='unprioritized-list'] [data-testid='work-item-row']", 1
    assert_select "td", /Unranked/
  end

  test "wraps response in turbo frame" do
    get unranked_items_url, headers: { "Turbo-Frame" => "unranked_items" }
    assert_select "turbo-frame#unranked_items"
  end

  test "filters out hidden statuses" do
    create_work_item_with_branch(project: @project, branch_name: "open-pr", title: "Open PR",
                                  gh_pr_number: 1, gh_pr_state: "open")
    create_work_item_with_branch(project: @project, branch_name: "just-branch", title: "Just Branch")

    get unranked_items_url(hide: "pr_open"), headers: { "Turbo-Frame" => "unranked_items" }
    assert_response :success
    assert_select "td", /Just Branch/
    assert_select "td", text: /Open PR/, count: 0
  end

  test "shows filter checkboxes for available statuses" do
    create_work_item_with_branch(project: @project, branch_name: "merged-pr", title: "Merged",
                                  gh_pr_number: 1, gh_pr_state: "merged")
    @project.work_items.create!(title: "Bare Item")

    get unranked_items_url, headers: { "Turbo-Frame" => "unranked_items" }
    assert_select "input[type=checkbox][value=merged]"
    assert_select "input[type=checkbox][value=none]"
    assert_select "input[type=checkbox][value=pr_open]", false
  end

  test "unchecked filters persist checkbox state" do
    create_work_item_with_branch(project: @project, branch_name: "merged-pr", title: "Merged",
                                  gh_pr_number: 1, gh_pr_state: "merged")
    @project.work_items.create!(title: "Bare Item")

    get unranked_items_url(hide: "merged"), headers: { "Turbo-Frame" => "unranked_items" }
    assert_select "input[type=checkbox][value=merged]:not([checked])"
    assert_select "input[type=checkbox][value=none][checked]"
  end

  test "paginates unranked items" do
    6.times { |i| @project.work_items.create!(title: "Item #{i}") }

    get unranked_items_url, headers: { "Turbo-Frame" => "unranked_items" }
    assert_select "[data-testid='pagination']"
    assert_select "[data-testid='unprioritized-list']", 5
  end

  test "pagination preserves filters" do
    6.times { |i| @project.work_items.create!(title: "Item #{i}") }
    create_work_item_with_branch(project: @project, branch_name: "pr", title: "PR Item",
                                  gh_pr_number: 1, gh_pr_state: "open")

    get unranked_items_url(hide: "pr_open"), headers: { "Turbo-Frame" => "unranked_items" }
    assert_select "nav[data-testid='pagination'] a[href*='hide=pr_open']"
  end

  test "returns empty frame when no unranked items" do
    get unranked_items_url, headers: { "Turbo-Frame" => "unranked_items" }
    assert_response :success
    assert_select "turbo-frame#unranked_items"
    assert_select "[data-testid='unprioritized-list']", 0
  end
end
