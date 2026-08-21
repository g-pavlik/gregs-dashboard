require "test_helper"

class WorkItemsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include TestAccountHelper

  setup do
    OmniAuth.config.test_mode = true
    login_as
  end

  teardown do
    OmniAuth.config.mock_auth[:github] = nil
  end

  test "soft_deprioritize schedules delayed job" do
    project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo")
    item = project.work_items.create!(title: "Winding Down", priority_position: 1)

    post soft_deprioritize_work_item_path(item)
    assert_response :accepted

    assert_enqueued_with(job: SoftDeprioritizeJob, args: [ item.id ])
  end

  test "soft_deprioritize resolves item by worktree_path, falls back to branch" do
    project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo")
    item = project.work_items.create!(title: "By Lookup", priority_position: 1)
    item.branches.create!(project: project, branch_name: "feat-x", worktree_path: "/work/wt-x")

    post soft_deprioritize_work_items_path, params: { worktree_path: "/work/wt-x" }
    assert_response :accepted
    assert_enqueued_with(job: SoftDeprioritizeJob, args: [ item.id ])

    post soft_deprioritize_work_items_path, params: { worktree_path: "/nope", branch: "feat-x" }
    assert_response :accepted

    post soft_deprioritize_work_items_path, params: { branch: "unknown" }
    assert_response :not_found
  end
end
