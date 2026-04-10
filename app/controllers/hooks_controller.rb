class HooksController < ActionController::API
  def receive
    api_token = ApiToken.authenticate(params[:token])
    return head :unauthorized unless api_token

    api_token.touch_usage!(ip: request.remote_ip)
    account = api_token.account

    case params[:type]
    when "tmux" then handle_tmux(account)
    when "git"  then handle_git(account)
    else render json: { error: "unknown type" }, status: :unprocessable_entity
    end
  end

  private

  def handle_tmux(account)
    # Match by session working directory (project root) first, fall back to socket path
    project = account.projects.find_by(path: params[:session_path]) if params[:session_path].present?
    project ||= account.projects.find_by(tmux_socket_path: params[:socket_path])
    unless project
      render json: { error: "no matching project", session_path: params[:session_path], socket_path: params[:socket_path] }, status: :not_found
      return
    end

    sessions = params[:sessions] || []
    main = project.main_branch

    # For each session, ensure a branch/work item exists, then set tmux_session
    active_branch_ids = []
    sessions.each do |session|
      branch_name = session[:branch]
      next if branch_name.blank? || branch_name == main

      worktree_path = session[:path]
      session_name = session[:name]

      wib = project.work_item_branches.find_by(branch_name: branch_name)
      if wib
        wib.update!(worktree_path: worktree_path) if wib.worktree_path != worktree_path
      else
        item = project.work_items.create!(title: branch_name.sub(/\A\d+-/, "").titleize)
        wib = item.branches.create!(project: project, branch_name: branch_name, worktree_path: worktree_path)
      end

      wib.update_column(:tmux_session, session_name) if wib.tmux_session != session_name
      active_branch_ids << wib.id
    end

    # Clear tmux_session from branches not in the active list
    project.work_item_branches.where.not(id: active_branch_ids).where.not(tmux_session: nil).update_all(tmux_session: nil)

    WorkItem.refresh_importance_scores!(project.work_items.active)
    Turbo::StreamsChannel.broadcast_refresh_to(project)

    render json: { status: "ok" }
  end

  def handle_git(account)
    project = account.projects.find_by(path: params[:repo_path])
    unless project
      render json: { error: "no project with path", repo_path: params[:repo_path] }, status: :not_found
      return
    end

    worktrees = (params[:worktrees] || []).to_h { |w| [w[:branch], w[:path]] }
    branches_seen = []

    # Update or create branches from the payload
    (params[:worktrees] || []).each do |wt|
      branch_name = wt[:branch]
      worktree_path = wt[:path]
      next if branch_name.blank? || branch_name == project.main_branch

      branches_seen << branch_name

      wib = project.work_item_branches.find_by(branch_name: branch_name)
      if wib
        wib.update!(worktree_path: worktree_path) if wib.worktree_path != worktree_path
      else
        item = project.work_items.create!(title: branch_name.sub(/\A\d+-/, "").titleize)
        item.branches.create!(project: project, branch_name: branch_name, worktree_path: worktree_path)
      end
    end

    # Clear worktree_path for branches no longer checked out
    project.work_item_branches.with_worktree.where.not(branch_name: branches_seen).find_each do |wib|
      wib.update!(worktree_path: nil) unless worktrees[wib.branch_name] == wib.worktree_path
    end

    WorkItem.refresh_importance_scores!(project.work_items.active)
    Turbo::StreamsChannel.broadcast_refresh_to(project)

    render json: { status: "ok" }
  end
end
