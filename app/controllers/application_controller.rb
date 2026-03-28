class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_project
  before_action :set_drawer_state

  private

  def set_project
    @project = Project.current
  end

  def set_drawer_state
    @drawer_open = session[:drawer_open] || false
  end
end
