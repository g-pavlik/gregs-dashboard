class BranchSyncJob < ApplicationJob
  def perform(project)
    branches = parse_branches(project)
    worktrees = parse_worktrees(project)

    branches.each do |branch|
      item = project.work_items.find_or_initialize_by(branch_name: branch)
      item.worktree_path = worktrees[branch]
      item.title ||= branch.sub(/\A\d+-/, "").titleize
      item.save!
    end

    # Update worktree_path for existing items not in top branches
    project.work_items.where.not(branch_name: [nil, ""] + branches).find_each do |item|
      item.update!(worktree_path: worktrees[item.branch_name])
    end
  end

  private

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
