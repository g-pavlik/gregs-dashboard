class WorkItem < ApplicationRecord
  has_ancestry
  has_many :branches, class_name: "WorkItemBranch", dependent: :destroy

  belongs_to :project, touch: true

  validates :project, presence: true

  STATUSES = %w[merged closed pr_open in_progress branch none].freeze
  STATUS_LABELS = { "merged" => "Merged", "closed" => "Closed", "pr_open" => "PR Open",
                    "in_progress" => "In Progress", "branch" => "Branch", "none" => "New" }.freeze

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }
  scope :by_importance, -> { order(importance_score: :desc, created_at: :desc) }

  # Status scopes — mirror work_item_status_key logic via SQL
  scope :status_pr_open, -> { where(has_pr("open")) }
  scope :status_merged,  -> { where(has_pr("merged")).where.not(has_pr("open")) }
  scope :status_closed,  -> {
    pr_closed = where(has_pr("closed")).where.not(has_pr("open")).where.not(has_pr("merged"))
    issue_closed = where(gh_issue_state: "closed").where.not(has_any_pr)
    pr_closed.or(issue_closed)
  }
  scope :status_in_progress, -> { where(gh_issue_state: "open").where.not(has_any_pr) }
  scope :status_branch, -> {
    has_branch = WorkItemBranch.where("work_item_branches.work_item_id = work_items.id").arel.exists
    where(has_branch).where.not(has_any_pr).where(gh_issue_number: nil)
  }
  scope :status_none, -> {
    has_branch = WorkItemBranch.where("work_item_branches.work_item_id = work_items.id").arel.exists
    where.not(has_branch)
  }

  def self.has_pr(state)
    WorkItemBranch.where("work_item_branches.work_item_id = work_items.id").where(gh_pr_state: state).arel.exists
  end

  def self.has_any_pr
    WorkItemBranch.where("work_item_branches.work_item_id = work_items.id").where.not(gh_pr_state: nil).arel.exists
  end

  def self.excluding_statuses(hidden)
    return all if hidden.blank?
    hidden.inject(all) { |scope, status| scope.where.not(id: public_send("status_#{status}")) }
  end

  def self.refresh_importance_scores!(scope = all)
    scope.includes(:branches).find_each(&:refresh_importance_score!)
  end

  def sync_interval
    return 5.minutes if priority_position.nil?
    ((priority_position - 1) * 4 + 1).minutes
  end

  def display_pr_state
    states = branches.map(&:gh_pr_state).compact
    return nil if states.empty?
    return "open" if states.include?("open")
    return "merged" if states.include?("merged")
    states.first
  end

  def compute_importance_score
    score = 0
    score += 1 if branches.any?
    score += 1 if gh_issue_number.present?
    score += 2 if branches.any? { |b| b.worktree_path.present? }
    score += 3 if branches.any? { |b| b.gh_pr_number.present? }
    score += 4 if branches.any? { |b| b.tmux_session.present? }
    score -= 20 if display_pr_state == "merged"
    score
  end

  def refresh_importance_score!
    new_score = compute_importance_score
    update_column(:importance_score, new_score) if importance_score != new_score
  end
end
