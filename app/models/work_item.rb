class WorkItem < ApplicationRecord
  has_ancestry
  has_many :branches, class_name: "WorkItemBranch", dependent: :destroy

  belongs_to :project, touch: true

  validates :project, presence: true

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }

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

  def importance_score
    score = 0
    score += 1 if branches.any?
    score += 1 if gh_issue_number.present?
    score += 2 if branches.any? { |b| b.worktree_path.present? }
    score += 3 if branches.any? { |b| b.gh_pr_number.present? }
    score += 4 if branches.any? { |b| b.tmux_session.present? }
    score -= 20 if display_pr_state == "merged"
    score
  end
end
