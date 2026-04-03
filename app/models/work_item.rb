class WorkItem < ApplicationRecord
  has_ancestry

  belongs_to :project, touch: true

  validates :project, presence: true

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }

  def sync_interval
    return 5.minutes if priority_position.nil?
    ((priority_position - 1) * 4 + 1).minutes
  end

  def relative_worktree_path
    return nil if worktree_path.blank? || project.path.blank?
    Pathname.new(worktree_path).relative_path_from(Pathname.new(project.path)).to_s
  rescue ArgumentError
    worktree_path
  end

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
