module DashboardBroadcaster
  extend ActiveSupport::Concern

  private

  def broadcast_cell(project, item, cell_name, locals = {})
    Turbo::StreamsChannel.broadcast_replace_to(
      project,
      target: "work_item_#{item.id}_#{cell_name}",
      partial: "dashboard/cell_#{cell_name}",
      locals: { item: item }.merge(locals)
    )
  end

  def broadcast_tmux_cell(project, item, tmux_sessions)
    broadcast_cell(project, item, "tmux", tmux_sessions: tmux_sessions)
  end

  def broadcast_pr_cell(project, item)
    broadcast_cell(project, item, "pr", github_repo: project.github_repo)
  end

  def broadcast_issue_cell(project, item)
    broadcast_cell(project, item, "issue", github_repo: project.github_repo)
  end

  def broadcast_status_cell(project, item)
    broadcast_cell(project, item, "status")
  end
end
