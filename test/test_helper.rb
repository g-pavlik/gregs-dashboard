ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

OmniAuth.config.test_mode = true
ALLOWED_GITHUB_USERS.dup.push("testuser").freeze unless ALLOWED_GITHUB_USERS.include?("testuser")
silence_warnings { Object.const_set(:ALLOWED_GITHUB_USERS, (ALLOWED_GITHUB_USERS + ["testuser"]).freeze) }

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all
  end
end

module TestAccountHelper
  TEST_GITHUB_UID = "test-uid-12345"
  TEST_GITHUB_USERNAME = "testuser"

  def current_account
    @current_account ||= Account.find_or_create_by!(github_uid: TEST_GITHUB_UID) do |a|
      a.github_username = TEST_GITHUB_USERNAME
    end
  end

  def create_project(**attrs)
    attrs[:forge] = "github" unless attrs.key?(:forge)
    current_account.projects.create!(**attrs)
  end

  # For integration tests — set session to log in via OmniAuth test mode
  def login_as(account = nil)
    account ||= current_account
    OmniAuth.config.mock_auth[:github] = OmniAuth::AuthHash.new(
      provider: "github",
      uid: account.github_uid || TEST_GITHUB_UID,
      info: { nickname: account.github_username || TEST_GITHUB_USERNAME, image: nil },
      credentials: { token: "fake" }
    )
    get "/auth/github/callback"
  end
end

module WorkItemTestHelper
  include TestAccountHelper
  BRANCH_ATTRS = %i[
    branch_name worktree_path gh_pr_number gh_pr_state gh_pr_review_decision
    gh_pr_base_branch gh_pr_checks_state gh_pr_checks_failed
    gh_pr_review_thread_count last_synced_at tmux_session
  ].freeze

  def create_work_item_with_branch(project:, branch_name: nil, **attrs)
    branch_attrs = attrs.extract!(*BRANCH_ATTRS)
    branch_attrs[:branch_name] = branch_name if branch_name
    item = project.work_items.create!(**attrs)
    if branch_attrs[:branch_name].present?
      item.branches.create!(project: project, **branch_attrs)
    end
    item
  end

  def find_branch(project, branch_name)
    project.work_item_branches.find_by(branch_name: branch_name)
  end
end
