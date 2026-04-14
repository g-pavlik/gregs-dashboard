class SessionsController < ApplicationController
  skip_before_action :require_login
  layout "minimal", only: :new

  def new
  end

  def create
    auth = request.env["omniauth.auth"]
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

  def destroy
    session.delete(:account_id)
    redirect_to root_path
  end

  def failure
    redirect_to root_path, alert: "GitHub auth failed: #{params[:message]}"
  end
end
