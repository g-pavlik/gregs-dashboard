class TmuxSyncJob < ApplicationJob
  attr_reader :tmux_sessions

   def perform(project)
    @tmux_sessions = {}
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
    project.work_items.where.not(worktree_path: nil).find_each do |item|
      session_name = sessions[item.worktree_path]
      @tmux_sessions[item.id] = session_name if session_name
    end
  end
end
