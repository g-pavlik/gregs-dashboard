class WorkItemsController < ApplicationController
  # Called from shell tooling (fhnuke) via curl, so no CSRF token available.
  # Safe to skip: GD_LOCAL binds the server to 127.0.0.1, and the action only
  # schedules a conditional deprioritization.
  skip_before_action :verify_authenticity_token, only: :soft_deprioritize

  def update
    item = @account.work_items.find(params[:id])
    item.update!(update_params)
    Turbo::StreamsChannel.broadcast_refresh_to(@account)
    head :ok
  end

  # "I'm probably done with this": check back in a minute — if the item's
  # tmux session is gone by then, drop it from the priorities list.
  # Member route takes :id; collection route resolves the item from
  # worktree_path/branch since shell callers don't know work item ids.
  def soft_deprioritize
    item = params[:id] ? @account.work_items.find(params[:id]) : find_item_by_branch
    return head :not_found unless item

    SoftDeprioritizeJob.set(wait: 1.minute).perform_later(item.id)
    head :accepted
  end

  private

  def update_params
    params.permit(:title, :archived)
  end

  def find_item_by_branch
    scope = WorkItemBranch.where(project: @account.projects)
    wib = scope.find_by(worktree_path: params[:worktree_path]) if params[:worktree_path].present?
    wib ||= scope.find_by(branch_name: params[:branch]) if params[:branch].present?
    wib&.work_item
  end
end
