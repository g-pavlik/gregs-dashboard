class BranchSyncJob < ApplicationJob
  def perform(project)
    branches = parse_branches(project)
    worktrees = parse_worktrees(project)

    branches.each do |branch|
      wib = project.work_item_branches.find_by(branch_name: branch)
      if wib
        wib.update!(worktree_path: worktrees[branch])
      else
        work_item = find_work_item_by_worktree(project, worktrees[branch])
        work_item ||= project.work_items.create!(title: branch.sub(/\A\d+-/, "").titleize)
        work_item.branches.create!(
          project: project,
          branch_name: branch,
          worktree_path: worktrees[branch]
        )
      end
    end

    # Update worktree_path for existing branches not in top branches
    project.work_item_branches.where.not(branch_name: branches).find_each do |wib|
      wib.update!(worktree_path: worktrees[wib.branch_name])
    end
  end

  private

  def find_work_item_by_worktree(project, worktree_path)
    return nil if worktree_path.blank?
    existing = project.work_item_branches.find_by(worktree_path: worktree_path)
    existing&.work_item
  end

  def parse_branches(project)
    path = Shellwords.escape(project.path)
    output = `git -C #{path} for-each-ref --sort=-committerdate --count=10 --format='%(refname:short)' refs/heads/ 2>/dev/null`
    output.strip.lines.map(&:strip).reject { |b| b == project.main_branch }
  end

  def parse_worktrees(project)
    path = Shellwords.escape(project.path)
    output = `git -C #{path} worktree list --porcelain 2>/dev/null`
    result = {}
    current_path = nil
    output.each_line do |line|
      case line
      when /^worktree (.+)/ then current_path = $1.strip
      when /^branch refs\/heads\/(.+)/ then result[$1.strip] = current_path
      end
    end
    result
  end
end
