class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  before_action :set_account
  before_action :require_login
  before_action :set_visible_project_ids

  private

  def set_account
    @account = Account.find_by(id: session[:account_id])

    # Auto-login: dev without OAuth configured, or GD_LOCAL production (see production.rb)
    if @account.nil? && login_bypass?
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

  def set_visible_project_ids
    return unless @account
    @visible_project_ids = @account.projects.visible.pluck(:id)
  end

  def visible_work_items
    @account.work_items.where(project_id: @visible_project_ids)
  end

  def login_bypass?
    # GD_LOCAL: single-user localhost deploy — server binds 127.0.0.1, no TLS, no login
    ENV["GD_LOCAL"].present? ||
      (!Rails.env.production? && Rails.application.credentials.dig(:github, :client_id).blank?)
  end
end
