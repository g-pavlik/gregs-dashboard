class ProjectSettingsController < ApplicationController
  def update
    @project.update!(project_params)
    redirect_to root_path
  end

  private

  def project_params
    params.require(:project).permit(:name, :path, :tmux_socket_path)
  end
end
