class BranchSyncJob < ApplicationJob
  def perform(project)
    branches = parse_branches(project)
    worktrees = parse_worktrees(project)

    branches.each do |branch|
      worktree_path = worktrees[branch]

      # Each branch gets its own work item (1:1 default)
      wib = project.work_item_branches.find_by(branch_name: branch)
      if wib
        wib.update!(worktree_path: worktree_path)
      else
        item = project.work_items.create!(title: branch.sub(/\A\d+-/, "").titleize)
        item.branches.create!(project: project, branch_name: branch, worktree_path: worktree_path)
      end
    end

    sync_worktree_paths(project, branches, worktrees)
  end

  private

  # Update worktree_path for all known branches based on current worktree state
  def sync_worktree_paths(project, top_branches, worktrees)
    project.work_item_branches.where.not(branch_name: top_branches).find_each do |wib|
      new_path = worktrees[wib.branch_name]
      wib.update!(worktree_path: new_path) if wib.worktree_path != new_path
    end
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
