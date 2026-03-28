class ProjectSettingsReflex < ApplicationReflex
  def toggle_drawer
    session[:drawer_open] = !session[:drawer_open]
  end

  def save
    project = Project.current
    project.update!(
      name: element.form_data["project[name]"],
      path: element.form_data["project[path]"],
      tmux_socket_dir: element.form_data["project[tmux_socket_dir]"],
      main_branch: element.form_data["project[main_branch]"]
    )
    session[:drawer_open] = false
  end
end
