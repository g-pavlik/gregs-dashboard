class SessionsController < ApplicationController
  skip_before_action :require_login
  layout "minimal", only: :new

  def new
  end

  def create
    auth = request.env["omniauth.auth"]
    case auth["provider"]
    when "github" then create_from_github(auth)
    when "gitlab" then create_from_gitlab(auth)
    else redirect_to root_path, alert: "Unknown provider: #{auth['provider']}"
    end
  end

  def destroy
    session.delete(:account_id)
    redirect_to root_path
  end

  def failure
    redirect_to root_path, alert: "Auth failed: #{params[:message]}"
  end

  private

  def create_from_github(auth)
    username = auth["info"]["nickname"]

    unless ALLOWED_GITHUB_USERS.include?(username)
      redirect_to root_path, alert: "#{username} is not invited"
      return
    end

    account = Account.find_or_create_by!(github_uid: auth["uid"]) do |a|
      a.github_username = username
    end
    account.update!(
      github_username: username,
      github_avatar_url: auth["info"]["image"]
    )
    session[:account_id] = account.id
    redirect_to root_path
  end

  def create_from_gitlab(auth)
    info = auth["info"] || {}
    username = info["nickname"] || info["username"]

    unless ALLOWED_GITLAB_USERS.include?(username)
      redirect_to root_path, alert: "#{username} is not invited"
      return
    end

    account = Account.find_or_create_by!(gitlab_uid: auth["uid"]) do |a|
      a.gitlab_username = username
    end
    account.update!(
      gitlab_username: username,
      gitlab_avatar_url: info["image"]
    )
    session[:account_id] = account.id
    redirect_to root_path
  end
end
