class ApiTokensController < ApplicationController
  def create
    name = params.require(:api_token).permit(:name)[:name]
    @token_record, @plaintext_token = ApiToken.generate_for(@account, name: name)

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(
          "token-section",
          partial: "api_tokens/token_section",
          locals: { account: @account, plaintext_token: @plaintext_token, token_name: name }
        )
      end
      format.html { redirect_to root_path }
    end
  end

  def destroy
    token = @account.api_tokens.find(params[:id])
    token.destroy!

    respond_to do |format|
      format.turbo_stream do
        render turbo_stream: turbo_stream.replace(
          "token-section",
          partial: "api_tokens/token_section",
          locals: { account: @account }
        )
      end
      format.html { redirect_to root_path }
    end
  end
end
