class ProjectSettingsReflex < ApplicationReflex
  def toggle_drawer
    session[:drawer_open] = !session[:drawer_open]
  end
end
