require "test_helper"

class ProcessGithubWebhookJobTest < ActiveSupport::TestCase
  include TestAccountHelper

  setup do
    @project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo", forge: "github")
    @job = ProcessGithubWebhookJob.new
  end

  test "pull_request opened creates work item and branch" do
    payload = {
      "action" => "opened",
      "pull_request" => {
        "number" => 42,
        "title" => "Add feature",
        "state" => "open",
        "merged" => false,
        "head" => { "ref" => "42-add-feature" },
        "base" => { "ref" => "main" },
        "body" => ""
      }
    }

    @job.perform(@project.id, "pull_request", payload)

    wib = @project.work_item_branches.find_by(branch_name: "42-add-feature")
    assert_not_nil wib
    assert_equal 42, wib.gh_pr_number
    assert_equal "open", wib.gh_pr_state
    assert_equal "main", wib.gh_pr_base_branch
  end

  test "pull_request closed with merged sets merged state" do
    item = @project.work_items.create!(title: "Feature")
    wib = item.branches.create!(project: @project, branch_name: "feat", gh_pr_number: 10, gh_pr_state: "open")

    payload = {
      "action" => "closed",
      "pull_request" => {
        "number" => 10,
        "title" => "Feature",
        "state" => "closed",
        "merged" => true,
        "head" => { "ref" => "feat" },
        "base" => { "ref" => "main" },
        "body" => ""
      }
    }

    @job.perform(@project.id, "pull_request", payload)

    assert_equal "merged", wib.reload.gh_pr_state
  end

  test "pull_request links closing issues from body" do
    payload = {
      "action" => "opened",
      "pull_request" => {
        "number" => 5,
        "title" => "Fix bug",
        "state" => "open",
        "merged" => false,
        "head" => { "ref" => "fix-bug" },
        "base" => { "ref" => "main" },
        "body" => "This fixes #123 and resolves #456"
      }
    }

    @job.perform(@project.id, "pull_request", payload)

    wib = @project.work_item_branches.find_by(branch_name: "fix-bug")
    assert_equal 123, wib.work_item.gh_issue_number
  end

  test "issues updates existing work item" do
    item = @project.work_items.create!(title: "Bug", gh_issue_number: 99, gh_issue_state: "open")

    payload = {
      "action" => "closed",
      "issue" => { "number" => 99, "state" => "closed" }
    }

    @job.perform(@project.id, "issues", payload)

    assert_equal "closed", item.reload.gh_issue_state
  end

  test "issues ignores unknown issue numbers" do
    payload = {
      "action" => "opened",
      "issue" => { "number" => 999, "state" => "open" }
    }

    assert_nothing_raised { @job.perform(@project.id, "issues", payload) }
  end

  test "check_suite completed updates checks state" do
    item = @project.work_items.create!(title: "Feature")
    wib = item.branches.create!(project: @project, branch_name: "feat", gh_pr_number: 1)

    payload = {
      "action" => "completed",
      "check_suite" => { "head_branch" => "feat", "conclusion" => "success" }
    }

    @job.perform(@project.id, "check_suite", payload)

    assert_equal "success", wib.reload.gh_pr_checks_state
  end

  test "check_run failure records failed check name" do
    item = @project.work_items.create!(title: "Feature")
    wib = item.branches.create!(project: @project, branch_name: "feat", gh_pr_number: 1)

    payload = {
      "action" => "completed",
      "check_run" => {
        "name" => "CI Tests",
        "conclusion" => "failure",
        "check_suite" => { "head_branch" => "feat" }
      }
    }

    @job.perform(@project.id, "check_run", payload)

    wib.reload
    assert_equal "failure", wib.gh_pr_checks_state
    assert_includes wib.gh_pr_checks_failed, "CI Tests"
  end

  test "pull_request_review updates review decision" do
    item = @project.work_items.create!(title: "Feature")
    wib = item.branches.create!(project: @project, branch_name: "feat", gh_pr_number: 1)

    payload = {
      "action" => "submitted",
      "review" => { "state" => "approved" },
      "pull_request" => { "number" => 1, "head" => { "ref" => "feat" } }
    }

    @job.perform(@project.id, "pull_request_review", payload)

    assert_equal "approved", wib.reload.gh_pr_review_decision
  end

  test "ping event logs successfully" do
    assert_difference "HookEvent.count", 1 do
      @job.perform(@project.id, "ping", {})
    end

    event = HookEvent.last
    assert_equal "github", event.hook_type
    assert_equal "ok", event.status
    assert_includes event.action_list, "Webhook configured successfully"
  end

  test "all events log to hook_events" do
    payload = {
      "action" => "opened",
      "pull_request" => {
        "number" => 1, "title" => "Test", "state" => "open", "merged" => false,
        "head" => { "ref" => "test" }, "base" => { "ref" => "main" }, "body" => ""
      }
    }

    assert_difference "HookEvent.count", 1 do
      @job.perform(@project.id, "pull_request", payload)
    end

    event = HookEvent.last
    assert_equal "github", event.hook_type
    assert_equal @project.id, event.project_id
  end
end
