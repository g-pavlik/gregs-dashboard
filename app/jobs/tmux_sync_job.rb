class TmuxSyncJob < ApplicationJob
  attr_reader :tmux_sessions, :branch_tmux_sessions

   def perform(project)
    @tmux_sessions = {}
    @branch_tmux_sessions = {}
    return if project.tmux_socket_path.blank?

    sessions = parse_sessions(project)
    match_sessions_to_work_items(project, sessions)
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

  def match_sessions_to_work_items(project, sessions)
    project.work_item_branches.with_worktree.find_each do |wib|
      session_name = sessions[wib.worktree_path]
      if session_name
        @tmux_sessions[wib.work_item_id] = session_name
        @branch_tmux_sessions[wib.id] = session_name
      end
    end
  end
end
