class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_account
  before_action :require_login
  before_action :set_project

  private

  def set_account
    @account = Account.find_by(id: session[:account_id])

    # Dev fallback: auto-login when OAuth not configured
    if @account.nil? && dev_bypass?
      @account = Account.first_or_create!
      session[:account_id] = @account.id
    end
  end

  def require_login
    return if @account

    respond_to do |format|
      format.html { redirect_to login_path }
      format.any { head :unauthorized }
    end
  end

  def set_project
    return unless @account
    @project = @account.projects.first_or_initialize(name: "My Project")
  end

  def dev_bypass?
    !Rails.env.production? && Rails.application.credentials.dig(:github, :client_id).blank?
  end
end
