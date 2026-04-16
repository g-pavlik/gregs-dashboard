require "test_helper"

class GithubSyncJobTest < ActiveSupport::TestCase
  include WorkItemTestHelper

  setup do
    @project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo", forge: "github")
    @project.account.update!(github_token: "fake-token", github_username: "testuser")
    @job = GithubSyncJob.new
    stub_github_repo("Org/repo")
  end

  teardown do
    unstub_github_repo
    GithubClient.singleton_class.remove_method(:new) if GithubClient.singleton_class.method_defined?(:new, false)
  end

  test "creates work items from PRs matching branches" do
    create_work_item_with_branch(project: @project, branch_name: "123-fix-auth", title: "Fix Auth")

    stub_client(
      pr_list_open: [
        {
          "number" => 42, "title" => "Fix auth flow", "state" => "OPEN",
          "reviewDecision" => "APPROVED", "baseRefName" => "main",
          "headRefName" => "123-fix-auth",
          "closingIssuesReferences" => [{ "number" => 123, "state" => "OPEN" }],
          "statusCheckRollup" => [{ "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" }]
        }
      ],
      issue_list_open: [{ "number" => 123, "title" => "Auth is broken", "state" => "OPEN" }],
      review_threads_batch: { 42 => 0 }
    )

    @job.perform(@project)

    branch = find_branch(@project, "123-fix-auth")
    assert_equal 42, branch.gh_pr_number
    assert_equal "open", branch.gh_pr_state
    assert_equal "approved", branch.gh_pr_review_decision
    assert_equal "main", branch.gh_pr_base_branch
    assert_equal "success", branch.gh_pr_checks_state
    assert_equal 123, branch.work_item.gh_issue_number
  end

  test "creates standalone work items for orphan issues" do
    stub_client(
      issue_list_open: [{ "number" => 99, "title" => "Standalone issue", "state" => "OPEN" }]
    )

    @job.perform(@project)

    item = @project.work_items.find_by(gh_issue_number: 99)
    assert_not_nil item
    assert_equal "Standalone issue", item.title
    assert_equal "open", item.gh_issue_state
    assert_empty item.branches
  end

  test "matches issues to branches by prefix" do
    create_work_item_with_branch(project: @project, branch_name: "99-some-feature", title: "Some Feature")

    stub_client(
      issue_list_open: [{ "number" => 99, "title" => "Feature request", "state" => "OPEN" }]
    )

    @job.perform(@project)

    branch = find_branch(@project, "99-some-feature")
    assert_equal 99, branch.work_item.gh_issue_number
    assert_equal "open", branch.work_item.gh_issue_state
  end

  test "discovers issue from branch prefix when issue is not assigned to me" do
    create_work_item_with_branch(project: @project, branch_name: "7736-pdf-export-for-imaging", title: "Pdf Export For Imaging")

    stub_client(
      issue_view: { "number" => 7736, "state" => "OPEN" }
    )

    @job.perform(@project)

    branch = find_branch(@project, "7736-pdf-export-for-imaging")
    assert_equal 7736, branch.work_item.gh_issue_number
    assert_equal "open", branch.work_item.gh_issue_state
  end

  test "does not overwrite existing issue link when discovering from branch prefix" do
    create_work_item_with_branch(
      project: @project, branch_name: "7736-pdf-export-for-imaging", title: "Pdf Export",
      gh_issue_number: 100, gh_issue_state: "open"
    )

    stub_client

    @job.perform(@project)

    branch = find_branch(@project, "7736-pdf-export-for-imaging")
    assert_equal 100, branch.work_item.gh_issue_number
  end

  test "skips branch prefix issue discovery for non-numeric branch prefixes" do
    create_work_item_with_branch(project: @project, branch_name: "refactor-pdf-export-cycle", title: "Refactor")

    stub_client

    @job.perform(@project)

    branch = find_branch(@project, "refactor-pdf-export-cycle")
    assert_nil branch.work_item.gh_issue_number
  end

  test "skips when no remote origin" do
    unstub_github_repo
    stub_github_repo(nil)

    assert_nothing_raised { @job.perform(@project) }
    assert_equal 0, @project.work_items.count
  end

  test "sync_merged_prs does not overwrite open PR with older merged PR on same branch" do
    create_work_item_with_branch(
      project: @project, branch_name: "reused-branch", title: "Reused Branch",
      gh_pr_number: 200, gh_pr_state: "open", gh_pr_review_decision: "review_required"
    )

    stub_client(
      pr_list_merged: [{ "number" => 100, "title" => "Old PR", "state" => "MERGED", "headRefName" => "reused-branch" }]
    )

    @job.perform(@project)

    branch = find_branch(@project, "reused-branch")
    assert_equal "open", branch.gh_pr_state
    assert_equal 200, branch.gh_pr_number
  end

  test "updates work items when PRs are merged" do
    create_work_item_with_branch(
      project: @project, branch_name: "feat-merged", title: "Merged Feature",
      gh_pr_number: 50, gh_pr_state: "open"
    )

    stub_client(
      pr_list_merged: [{ "number" => 50, "title" => "Merged Feature", "state" => "MERGED", "headRefName" => "feat-merged" }]
    )

    @job.perform(@project)

    assert_equal "merged", find_branch(@project, "feat-merged").gh_pr_state
  end

  test "sync_merged_prs discovers PR number for items without one" do
    create_work_item_with_branch(project: @project, branch_name: "feat-no-pr", title: "No PR Yet")

    stub_client(
      pr_list_merged: [{ "number" => 77, "title" => "No PR Yet", "state" => "MERGED", "headRefName" => "feat-no-pr" }]
    )

    @job.perform(@project)

    branch = find_branch(@project, "feat-no-pr")
    assert_equal 77, branch.gh_pr_number
    assert_equal "merged", branch.gh_pr_state
  end

  test "sync_prs updates all work_item_branches sharing a branch name" do
    item_a = create_work_item_with_branch(project: @project, branch_name: "shared-branch", title: "Item A")
    item_b = @project.work_items.create!(title: "Item B")
    item_b.branches.create!(project: @project, branch_name: "shared-branch")

    stub_client(
      pr_list_open: [
        {
          "number" => 55, "title" => "Shared PR", "state" => "OPEN",
          "reviewDecision" => nil, "baseRefName" => "main",
          "headRefName" => "shared-branch",
          "statusCheckRollup" => []
        }
      ]
    )

    @job.perform(@project)

    wibs = @project.work_item_branches.where(branch_name: "shared-branch")
    assert_equal 2, wibs.count
    wibs.each do |wib|
      assert_equal 55, wib.gh_pr_number
      assert_equal "open", wib.gh_pr_state
    end
  end

  test "syncs unresolved review thread count via GraphQL" do
    create_work_item_with_branch(project: @project, branch_name: "feat-a", title: "Feature A", gh_pr_number: 10, gh_pr_state: "open")
    create_work_item_with_branch(project: @project, branch_name: "feat-b", title: "Feature B", gh_pr_number: 20, gh_pr_state: "open")

    stub_client(
      review_threads_batch: { 10 => 1, 20 => 2 }
    )

    @job.perform(@project)

    assert_equal 1, find_branch(@project, "feat-a").gh_pr_review_thread_count
    assert_equal 2, find_branch(@project, "feat-b").gh_pr_review_thread_count
  end

  test "logs github_poll event after sync" do
    stub_client(pr_list_open: [], issue_list_open: [])

    assert_difference "HookEvent.count", 1 do
      @job.perform(@project)
    end

    event = HookEvent.last
    assert_equal "github_poll", event.hook_type
    assert_equal "ok", event.status
    assert_equal @project.id, event.project_id
    assert_includes event.action_list, "No changes"
  end

  test "logs github_poll with change details" do
    stub_client(
      pr_list_open: [{
        "number" => 99, "title" => "New PR", "state" => "OPEN",
        "reviewDecision" => nil, "baseRefName" => "main",
        "headRefName" => "new-branch",
        "closingIssuesReferences" => [],
        "statusCheckRollup" => []
      }],
      issue_list_open: [],
      review_threads_batch: {}
    )

    @job.perform(@project)

    event = HookEvent.last
    assert event.action_list.any? { |a| a.include?("Created WI") && a.include?("PR #99") }
  end

  private

  def stub_github_repo(repo)
    @original_github_repo ||= Project.instance_method(:github_repo)
    Project.define_method(:github_repo) { repo }
  end

  def unstub_github_repo
    Project.define_method(:github_repo, @original_github_repo) if @original_github_repo
  end

  def stub_client(pr_list_open: [], pr_list_merged: [], issue_list_open: [],
                  review_threads_batch: {}, pr_list_by_branch: [], issue_view: nil)
    client = GithubClient.new("Org/repo", token: "fake", username: "testuser")
    client.define_singleton_method(:pr_list_open) { pr_list_open }
    client.define_singleton_method(:pr_list_merged) { |**_| pr_list_merged }
    client.define_singleton_method(:issue_list_open) { issue_list_open }
    client.define_singleton_method(:review_threads_batch) { |_| review_threads_batch }
    client.define_singleton_method(:pr_list_by_branch) { |*_| pr_list_by_branch }
    client.define_singleton_method(:issue_view) { |_| issue_view }

    GithubClient.define_singleton_method(:new) { |*_args, **_kwargs| client }
  end
end
