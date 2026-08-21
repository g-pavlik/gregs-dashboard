class ProcessHookJob < ApplicationJob
  def perform(account_id, hook_type, payload, ip)
    account = Account.find(account_id)
    @actions = []

    case hook_type
    when "tmux" then handle_tmux(account, payload)
    when "git"  then handle_git(account, payload)
    when "ping"
      @actions << "Pong"
      log_event(account: account, hook_type: "ping", payload: payload, ip: payload["_ip"], status: "ok")
    end
  rescue => e
    log_event(account: account, hook_type: hook_type, payload: payload, ip: ip, status: "error", actions: [e.message])
    raise
  end

  private

  def handle_tmux(account, payload)
    sessions = payload["sessions"] || []

    # Group sessions by project (identified by github_repo extracted from remote)
    grouped = sessions.group_by { |s| Project.extract_repo_id(s["remote"]) }.reject { |k, _| k.blank? }

    if grouped.empty?
      log_event(account: account, hook_type: "tmux", payload: payload, ip: payload["_ip"], status: "skipped",
        actions: ["No sessions with git remote — git without remote is not supported"])
      return
    end

    projects_processed = []

    grouped.each do |_repo, project_sessions|
      representative = project_sessions.first
      project = Project.find_or_create_from_hook(
        account: account,
        repo_path: representative["repo_path"],
        remote_url: representative["remote"]
      )
      next unless project

      active_branch_ids = process_tmux_sessions(project, project_sessions)
      clear_stale_tmux_sessions(project, active_branch_ids)
      promote_tmux_items(project)
      WorkItem.refresh_importance_scores!(project.work_items.active)
      projects_processed << project
    end

    # Re-rank immediately so a stopped session's item slots in right after
    # the tmux-active group (or drops out entirely if nuked) in this broadcast,
    # instead of waiting for the next SyncAllJob.
    WorkItem.rank_stacks!(account) if projects_processed.any?

    Turbo::StreamsChannel.broadcast_refresh_to(account)

    @actions << "Synced #{sessions.size} sessions across #{projects_processed.size} projects" if @actions.empty?
    log_event(account: account, hook_type: "tmux", payload: payload, ip: payload["_ip"], status: "ok",
      project: projects_processed.first)
  end

  def handle_git(account, payload)
    # Resolve remote from the worktrees or repo_path
    remote_url = nil
    repo_path = payload["repo_path"]

    # The git hook doesn't send remote directly — resolve from the payload's repo_path
    # by checking if any existing project matches, or create from worktree data
    project = account.projects.find_by(path: repo_path)
    project ||= Project.find_or_create_from_hook(account: account, repo_path: repo_path, remote_url: payload["remote"])

    unless project
      log_event(account: account, hook_type: "git", payload: payload, ip: payload["_ip"], status: "skipped",
        actions: ["Git without remote is not supported"])
      return
    end

    worktrees = (payload["worktrees"] || []).to_h { |w| [w["branch"], w["path"]] }
    branches_seen = []

    (payload["worktrees"] || []).each do |wt|
      branch_name = wt["branch"]
      worktree_path = wt["path"]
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
    Turbo::StreamsChannel.broadcast_refresh_to(account)

    @actions << "Synced #{branches_seen.size} worktrees" if @actions.empty?
    log_event(account: account, project: project, hook_type: "git", payload: payload, ip: payload["_ip"], status: "ok")
  end

  def process_tmux_sessions(project, sessions)
    active_branch_ids = []

    sessions.each do |session|
      branch_name = session["branch"]
      next if branch_name.blank? || branch_name == project.main_branch

      worktree_path = session["path"]
      session_name = session["name"]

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
        wib.update!(tmux_session: session_name)
        @actions << "Set tmux session '#{session_name}' on #{branch_name}"
      end
      active_branch_ids << wib.id
    end

    active_branch_ids
  end

  def clear_stale_tmux_sessions(project, active_branch_ids)
    cleared = project.work_item_branches.where.not(id: active_branch_ids).where.not(tmux_session: nil)
    if cleared.any?
      cleared_names = cleared.pluck(:branch_name)
      cleared.find_each { |wib| wib.update!(tmux_session: nil) }
      @actions << "Cleared tmux session from #{cleared_names.join(', ')}"
    end
  end

  def promote_tmux_items(project)
    tmux_item_ids = project.work_item_branches.where.not(tmux_session: nil).select(:work_item_id)
    items_to_promote = project.work_items.active.unranked.where(id: tmux_item_ids)
    return if items_to_promote.empty?

    max_position = project.account.work_items.active.ranked.maximum(:priority_position) || 0
    items_to_promote.find_each do |item|
      max_position += 1
      item.update!(priority_position: max_position)
      @actions << "Promoted #{item.title} to position #{max_position}"
    end
  end

  def log_event(account:, hook_type:, payload:, ip:, status:, project: nil, actions: @actions)
    HookEvent.create!(
      account: account,
      project: project,
      hook_type: hook_type,
      source_ip: ip,
      status: status,
      actions: (actions || []).to_json,
      raw_payload: payload.to_json.truncate(2000)
    )

    Turbo::StreamsChannel.broadcast_refresh_to("hook_events")
  end
end
