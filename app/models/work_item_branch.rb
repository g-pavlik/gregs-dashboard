class WorkItemBranch < ApplicationRecord
  belongs_to :work_item, touch: true
  belongs_to :project

  validates :branch_name, presence: true
  validates :branch_name, uniqueness: { scope: :work_item_id }

  scope :with_open_pr, -> { where(gh_pr_state: "open") }
  scope :with_any_pr, -> { where.not(gh_pr_number: nil) }
  scope :with_worktree, -> { where.not(worktree_path: [nil, ""]) }

  def self.for_display
    open = with_open_pr.to_a
    return open if open.any?
    where(gh_pr_state: "merged").order(updated_at: :desc).limit(1).to_a
  end

  def relative_worktree_path(project_path)
    return nil if worktree_path.blank? || project_path.blank?
    Pathname.new(worktree_path).relative_path_from(Pathname.new(project_path)).to_s
  rescue ArgumentError
    worktree_path
  end
end
