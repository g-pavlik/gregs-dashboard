class TmuxSyncJob < ApplicationJob
  def perform(project)
    return if project.tmux_socket_path.blank?

    sessions = parse_sessions(project)

    project.work_item_branches.with_worktree.find_each do |wib|
      new_value = sessions[wib.worktree_path]
      wib.update_column(:tmux_session, new_value) if wib.tmux_session != new_value
    end

    # Clear sessions from branches that lost their worktree
    project.work_item_branches.where(worktree_path: [nil, ""]).where.not(tmux_session: nil).update_all(tmux_session: nil)
  end

  private

  def parse_sessions(project)
    socket = Shellwords.escape(project.tmux_socket_path)
    output = `tmux -S #{socket} list-sessions -F '\#{session_name}:\#{session_path}' 2>/dev/null`
    result = {}
    output.strip.lines.each do |line|
      name, path = line.strip.split(":", 2)
      result[path] = name if name.present? && path.present?
    end
    result
  end
end
