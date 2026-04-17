class GitlabTokensController < ApplicationController
  def update
    token = params[:gitlab_token]

    if token.present? && token != "••••••••"
      @account.update!(gitlab_token: token, gitlab_username: nil)
      @account.resolve_gitlab_username!
    end

    redirect_to root_path
  end
end
