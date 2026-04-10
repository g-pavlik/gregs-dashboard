class HooksController < ActionController::API
  def receive
    api_token = ApiToken.authenticate(params[:token])
    unless api_token
      log_event(account: nil, status: "unauthorized", actions: ["Token not found"])
      return head :unauthorized
    end

    api_token.touch_usage!(ip: request.remote_ip)
    @account = api_token.account
    @actions = []

    case params[:type]
    when "tmux" then handle_tmux
    when "git"  then handle_git
    else
      log_event(status: "error", actions: ["Unknown hook type: #{params[:type]}"])
      render json: { error: "unknown type" }, status: :unprocessable_entity
    end
  end

  private

  def handle_tmux
    project = find_project_for_tmux
    unless project
      log_event(status: "not_found", actions: ["No project matching session_path=#{params[:session_path]} or socket_path=#{params[:socket_path]}"])
      render json: { error: "no matching project" }, status: :not_found
      return
    end

    sessions = params[:sessions] || []
    main = project.main_branch

    active_branch_ids = []
    sessions.each do |session|
      branch_name = session[:branch]
      next if branch_name.blank? || branch_name == main

      worktree_path = session[:path]
      session_name = session[:name]

      wib = project.work_item_branches.find_by(branch_name: branch_name)
      if wib
        if wib.worktree_path != worktree_path
          wib.update!(worktree_path: worktree_path)
          @actions << "Updated worktree for #{branch_name} on WI##{wib.work_item_id}"
        end
      else
        item = project.work_items.create!(title: branch_name.sub(/\A\d+-/, "").titleize)
        wib = item.branches.create!(project: project, branch_name: branch_name, worktree_path: worktree_path)
        @actions << "Created WI##{item.id} [#{item.title}] for branch #{branch_name}"
      end

      if wib.tmux_session != session_name
        wib.update_column(:tmux_session, session_name)
        @actions << "Set tmux session '#{session_name}' on #{branch_name}"
      end
      active_branch_ids << wib.id
    end

    cleared = project.work_item_branches.where.not(id: active_branch_ids).where.not(tmux_session: nil)
    if cleared.any?
      cleared_names = cleared.pluck(:branch_name)
      cleared.update_all(tmux_session: nil)
      @actions << "Cleared tmux session from #{cleared_names.join(', ')}"
    end

    WorkItem.refresh_importance_scores!(project.work_items.active)
    Turbo::StreamsChannel.broadcast_refresh_to(project)

    @actions << "Synced #{sessions.size} sessions" if @actions.empty?
    log_event(project: project, status: "ok")
    render json: { status: "ok" }
  end

  def handle_git
    project = @account.projects.find_by(path: params[:repo_path])
    unless project
      log_event(status: "not_found", actions: ["No project matching repo_path=#{params[:repo_path]}"])
      render json: { error: "no project with path" }, status: :not_found
      return
    end

    worktrees = (params[:worktrees] || []).to_h { |w| [w[:branch], w[:path]] }
    branches_seen = []

    (params[:worktrees] || []).each do |wt|
      branch_name = wt[:branch]
      worktree_path = wt[:path]
      next if branch_name.blank? || branch_name == project.main_branch

      branches_seen << branch_name

      wib = project.work_item_branches.find_by(branch_name: branch_name)
      if wib
        if wib.worktree_path != worktree_path
          wib.update!(worktree_path: worktree_path)
          @actions << "Updated worktree for #{branch_name} on WI##{wib.work_item_id}"
        end
      else
        item = project.work_items.create!(title: branch_name.sub(/\A\d+-/, "").titleize)
        item.branches.create!(project: project, branch_name: branch_name, worktree_path: worktree_path)
        @actions << "Created WI##{item.id} [#{item.title}] for branch #{branch_name}"
      end
    end

    project.work_item_branches.with_worktree.where.not(branch_name: branches_seen).find_each do |wib|
      unless worktrees[wib.branch_name] == wib.worktree_path
        wib.update!(worktree_path: nil)
        @actions << "Cleared worktree from #{wib.branch_name}"
      end
    end

    WorkItem.refresh_importance_scores!(project.work_items.active)
    Turbo::StreamsChannel.broadcast_refresh_to(project)

    @actions << "Synced #{branches_seen.size} worktrees" if @actions.empty?
    log_event(project: project, status: "ok")
    render json: { status: "ok" }
  end

  def find_project_for_tmux
    project = @account.projects.find_by(path: params[:session_path]) if params[:session_path].present?
    project || @account.projects.find_by(tmux_socket_path: params[:socket_path])
  end

  def log_event(status:, account: @account, project: nil, actions: @actions)
    # For unauthorized requests we don't have an account — skip DB logging
    return unless account

    event = HookEvent.create!(
      account: account,
      project: project,
      hook_type: params[:type] || "unknown",
      source_ip: request.remote_ip,
      status: status,
      actions: (actions || []).to_json,
      raw_payload: request.raw_post.truncate(2000)
    )

    Turbo::StreamsChannel.broadcast_prepend_to(
      "hook_events",
      target: "hook_events",
      partial: "hook_events/event_row",
      locals: { event: event }
    )
  end
end
