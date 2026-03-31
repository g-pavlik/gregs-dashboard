class WorkItemsController < ApplicationController
  def update
    item = @project.work_items.find(params[:id])
    item.update!(update_params)
    Turbo::StreamsChannel.broadcast_refresh_to(@project) if item.archived?
    head :ok
  end

  private

  def update_params
    params.permit(:title, :archived)
  end
end
