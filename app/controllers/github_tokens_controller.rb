class GithubTokensController < ApplicationController
  def update
    token = params[:github_token]

    if token.present? && token != "••••••••"
      @account.update!(github_token: token, github_username: nil)
      @account.resolve_github_username!
    end

    redirect_to root_path
  end
end
