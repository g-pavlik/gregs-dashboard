class WorkItemsController < ApplicationController
  def update
    item = @project.work_items.find(params[:id])
    item.update!(update_params)
    DanglingSessionsJob.perform_later(@project) if item.archived?
    head :ok
  end

  private

  def update_params
    params.permit(:title, :archived)
  end
end
