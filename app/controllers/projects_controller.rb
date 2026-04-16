class ProjectsController < ApplicationController
  def update_visibility
    project = @account.projects.find(params[:id])
    project.update!(visible: params[:visible])
    Turbo::StreamsChannel.broadcast_refresh_to(@account)
    head :ok
  end
end
