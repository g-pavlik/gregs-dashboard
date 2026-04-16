class ProjectSettingsController < ApplicationController
  def update
    project = @account.projects.find(params[:project][:id] || params[:id])
    project.update!(project_params)
    redirect_to root_path
  end

  private

  def project_params
    params.require(:project).permit(:name, :main_branch)
  end
end
