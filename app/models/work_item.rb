class WorkItem < ApplicationRecord
  has_ancestry

  belongs_to :project, touch: true

  validates :project, presence: true

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }

  def importance_score(tmux_sessions = {})
    score = 0
    score += 1 if branch_name.present?
    score += 1 if gh_issue_number.present?
    score += 2 if worktree_path.present?
    score += 3 if gh_pr_number.present?
    score += 4 if tmux_sessions[id]
    score
  end
end
