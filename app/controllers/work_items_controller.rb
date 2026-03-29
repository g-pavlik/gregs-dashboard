class WorkItemsController < ApplicationController
  def update
    @project.work_items.find(params[:id]).update!(title: params[:title])
    head :ok
  end
end
