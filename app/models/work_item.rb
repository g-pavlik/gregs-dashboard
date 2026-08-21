class WorkItem < ApplicationRecord
  has_ancestry
  has_many :branches, class_name: "WorkItemBranch", dependent: :destroy

  belongs_to :project, touch: true

  validates :project, presence: true

  STATUSES = %w[merged closed pr_open new branch bare].freeze
  STATUS_LABELS = { "merged" => "Merged", "closed" => "Closed", "pr_open" => "PR Open",
                    "new" => "New", "branch" => "Branch", "bare" => "Bare" }.freeze

  scope :active, -> { where(archived: false) }
  scope :ranked, -> { where.not(priority_position: nil).order(:priority_position) }
  scope :unranked, -> { where(priority_position: nil) }
  scope :by_importance, -> { order(importance_score: :desc, created_at: :desc) }

  # Status scopes — mirror status_key logic via SQL
  scope :status_pr_open, -> { where(has_pr("open")) }
  scope :status_merged,  -> { where(has_pr("merged")).where.not(has_pr("open")) }
  scope :status_closed,  -> {
    pr_closed = where(has_pr("closed")).where.not(has_pr("open")).where.not(has_pr("merged"))
    issue_closed = where(gh_issue_state: "closed").where.not(has_any_pr)
    pr_closed.or(issue_closed)
  }
  scope :status_new, -> { where(gh_issue_state: "open").where.not(has_any_pr) }
  scope :status_branch, -> {
    has_branch = WorkItemBranch.where("work_item_branches.work_item_id = work_items.id").arel.exists
    where(has_branch).where.not(has_any_pr).where(gh_issue_number: nil)
  }
  scope :status_bare, -> {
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

  # Reorder all ranked roots for an account: tmux-active work first, then
  # live work, with fully-resolved subtrees (every item merged/closed) sunk
  # to the bottom so live children of a freshly-merged top item bubble up.
  # Children always follow their parent.
  def self.rank_stacks!(account)
    ranked_roots = account.work_items.active.ranked.roots.order(:priority_position).includes(:branches).to_a

    # Stable partition: roots with tmux sessions first, then without
    with_tmux, without_tmux = ranked_roots.partition { |root| subtree_has_tmux?(root) }
    live_roots, done_roots = (with_tmux + without_tmux).partition { |root| subtree_has_live_work?(root) }

    ordered = (live_roots + done_roots).flat_map { |root| subtree_in_order(root) }
    ordered.each_with_index do |item, idx|
      next if item.priority_position == idx + 1
      item.update_column(:priority_position, idx + 1)
    end
  end

  def self.subtree_has_tmux?(item)
    return true if item.branches.any? { |b| b.tmux_session.present? }
    item.children.includes(:branches).any? { |child| subtree_has_tmux?(child) }
  end

  def self.subtree_has_live_work?(item)
    return true unless item.status_key.in?(%w[merged closed])
    item.children.includes(:branches).any? { |child| subtree_has_live_work?(child) }
  end

  def self.subtree_in_order(item)
    [item] + item.children.includes(:branches).flat_map { |child| subtree_in_order(child) }
  end

  private_class_method :subtree_has_tmux?, :subtree_has_live_work?, :subtree_in_order

  def sync_interval
    return 5.minutes if priority_position.nil?
    ((priority_position - 1) * 4 + 1).minutes
  end

  def status_key
    pr = display_pr_state
    if pr == "merged" then "merged"
    elsif pr == "closed" then "closed"
    elsif gh_issue_state == "closed" && pr.blank? then "closed"
    elsif pr == "open" then "pr_open"
    elsif gh_issue_state == "open" then "new"
    elsif branches.any? then "branch"
    else "bare"
    end
  end

  def status_label
    STATUS_LABELS[status_key]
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
