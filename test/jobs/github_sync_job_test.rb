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
        "closingIssuesReferences" => [{ "number" => 123, "state" => "OPEN" }],
        "statusCheckRollup" => [
          { "name" => "CI", "status" => "COMPLETED", "conclusion" => "SUCCESS" }
        ]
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
    assert_equal "success", item.gh_pr_checks_state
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

  test "discovers issue from branch prefix when issue is not assigned to me" do
    @project.work_items.create!(branch_name: "7736-pdf-export-for-imaging", title: "Pdf Export For Imaging")

    issue_view_json = { "number" => 7736, "title" => "PDF export for imaging", "state" => "OPEN" }.to_json

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        "[]"  # issue not assigned to @me
      elsif cmd.include?("gh issue view 7736")
        issue_view_json
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "7736-pdf-export-for-imaging")
    assert_equal 7736, item.gh_issue_number
    assert_equal "open", item.gh_issue_state
  end

  test "does not overwrite existing issue link when discovering from branch prefix" do
    @project.work_items.create!(
      branch_name: "7736-pdf-export-for-imaging",
      title: "Pdf Export",
      gh_issue_number: 100,
      gh_issue_state: "open"
    )

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        "[]"
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "7736-pdf-export-for-imaging")
    assert_equal 100, item.gh_issue_number
  end

  test "skips branch prefix issue discovery for non-numeric branch prefixes" do
    @project.work_items.create!(branch_name: "refactor-pdf-export-cycle", title: "Refactor")

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        "[]"
      else
        ""
      end
    end

    @job.perform(@project)

    item = @project.work_items.find_by(branch_name: "refactor-pdf-export-cycle")
    assert_nil item.gh_issue_number
  end

  test "skips when no remote origin" do
    @job.define_singleton_method(:`) do |cmd|
      ""
    end

    assert_nothing_raised { @job.perform(@project) }
    assert_equal 0, @project.work_items.count
  end

  test "syncs unresolved review thread count via GraphQL" do
    @project.work_items.create!(
      branch_name: "feat-a", title: "Feature A",
      gh_pr_number: 10, gh_pr_state: "open"
    )
    @project.work_items.create!(
      branch_name: "feat-b", title: "Feature B",
      gh_pr_number: 20, gh_pr_state: "open"
    )

    graphql_response = {
      "data" => {
        "repository" => {
          "pr10" => {
            "number" => 10,
            "reviewThreads" => { "nodes" => [
              { "isResolved" => false },
              { "isResolved" => true }
            ] }
          },
          "pr20" => {
            "number" => 20,
            "reviewThreads" => { "nodes" => [
              { "isResolved" => false },
              { "isResolved" => false }
            ] }
          }
        }
      }
    }.to_json

    @job.define_singleton_method(:`) do |cmd|
      if cmd.include?("remote get-url")
        "git@github.com:Org/repo.git"
      elsif cmd.include?("gh api graphql")
        graphql_response
      elsif cmd.include?("gh pr list")
        "[]"
      elsif cmd.include?("gh issue list")
        "[]"
      else
        ""
      end
    end

    @job.perform(@project)

    assert_equal 1, @project.work_items.find_by(gh_pr_number: 10).gh_pr_review_thread_count
    assert_equal 2, @project.work_items.find_by(gh_pr_number: 20).gh_pr_review_thread_count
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
