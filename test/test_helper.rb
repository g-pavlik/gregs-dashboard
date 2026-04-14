ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

OmniAuth.config.test_mode = true

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all
  end
end

module TestAccountHelper
  def create_project(**attrs)
    account = Account.current
    account.projects.create!(**attrs)
  end

  # For integration tests — set session to log in
  def login_as(account)
    post "/auth/github/callback", env: {
      "omniauth.auth" => OmniAuth::AuthHash.new(
        uid: account.github_uid || "test-uid",
        info: { nickname: account.github_username || "testuser", image: nil },
        credentials: { token: "fake" }
      )
    }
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
