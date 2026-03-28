require "test_helper"

class GithubSyncJobTest < ActiveSupport::TestCase
  setup do
    @project = Project.create!(name: "Test", path: "/work/test-repo")
    @job = GithubSyncJob.new
  end

  test "creates work items from PRs matching branches" do
    # Pre-existing branch item
    @project.work_items.create!(branch_name: "123-fix-auth", title: "Fix Auth")

    pr_json = [
      {
        "number" => 42,
        "title" => "Fix auth flow",
        "state" => "OPEN",
        "reviewDecision" => "APPROVED",
        "baseRefName" => "main",
        "headRefName" => "123-fix-auth",
        "closingIssuesReferences" => [{ "number" => 123, "state" => "OPEN" }]
      }
    ].to_json

    issue_json = [
      { "number" => 123, "title" => "Auth is broken", "state" => "OPEN" }
    ].to_json

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh pr list")
        pr_json
      elsif cmd.include?("gh issue list")
        issue_json
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "123-fix-auth")
    assert_equal 42, item.gh_pr_number
    assert_equal "open", item.gh_pr_state
    assert_equal "approved", item.gh_pr_review_decision
    assert_equal "main", item.gh_pr_base_branch
    assert_equal 123, item.gh_issue_number
  end

  test "creates standalone work items for orphan issues" do
    issue_json = [
      { "number" => 99, "title" => "Standalone issue", "state" => "OPEN" }
    ].to_json

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "https://github.com/Org/repo.git"
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        issue_json
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(gh_issue_number: 99)
    assert_not_nil item
    assert_equal "Standalone issue", item.title
    assert_equal "open", item.gh_issue_state
    assert_nil item.branch_name
  end

  test "matches issues to branches by prefix" do
    @project.work_items.create!(branch_name: "99-some-feature", title: "Some Feature")

    issue_json = [
      { "number" => 99, "title" => "Feature request", "state" => "OPEN" }
    ].to_json

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        issue_json
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "99-some-feature")
    assert_equal 99, item.gh_issue_number
    assert_equal "open", item.gh_issue_state
  end

  test "skips when no remote origin" do
    @job.define_singleton_method(:`) do |cmd|
      ""
    end

    assert_nothing_raised { @job.perform(@project) }
    assert_equal 0, @project.work_items.count
  end

  test "handles invalid JSON gracefully" do
    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      else
        "not valid json"
      end
    end

    assert_nothing_raised { @job.perform(@project) }
  end
end
