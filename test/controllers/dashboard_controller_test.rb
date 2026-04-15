require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include WorkItemTestHelper

  setup do
    login_as
  end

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

  test "enqueues SyncAllJob instead of running synchronously" do
    Rails.cache.clear
    project = create_project(name: "Test", path: "/work/gregs-project-dashboard")

    assert_enqueued_with(job: SyncAllJob, args: [project]) do
      get root_url
    end

    assert_response :success
  end

  test "debounces SyncAllJob on rapid page loads" do
    Rails.cache.clear
    create_project(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    get root_url
    get root_url
    get root_url

    enqueued = queue_adapter.enqueued_jobs.select { |j| j["job_class"] == "SyncAllJob" }
    assert_equal 1, enqueued.size
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "includes turbo_stream_from for project subscription" do
    create_project(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    get root_url
    assert_select "turbo-cable-stream-source"
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "renders cell partials with correct ids" do
    project = create_project(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    item = create_work_item_with_branch(
      project: project, branch_name: "feature-test", title: "Feature Test",
      priority_position: 1, gh_pr_number: 42, gh_pr_state: "open"
    )

    get root_url
    assert_select "td#work_item_#{item.id}_tmux"
    assert_select "td#work_item_#{item.id}_pr"
    assert_select "td#work_item_#{item.id}_issue"
    assert_select "td#work_item_#{item.id}_status"
  ensure
    SyncAllJob.define_method(:perform, original_perform) if original_perform
  end

  test "displays work items in two sections" do
    project = create_project(name: "Test", path: "/work/gregs-project-dashboard")

    original_perform = SyncAllJob.instance_method(:perform)
    SyncAllJob.define_method(:perform) { |_project| }

    create_work_item_with_branch(project: project, branch_name: "feature-test", title: "Feature Test", priority_position: 1)
    create_work_item_with_branch(project: project, branch_name: "42-fix-bug", title: "Fix Bug", gh_pr_number: 10, gh_pr_state: "open")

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
