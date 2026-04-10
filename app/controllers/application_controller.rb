class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_account
  before_action :set_project

  private

  def set_account
    @account = Account.current
  end

  def set_project
    @project = @account.projects.first_or_initialize(name: "My Project")
  end
end
