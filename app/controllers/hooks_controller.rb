class HooksController < ActionController::API
  def receive
    api_token = ApiToken.authenticate(params[:token])
    return head :unauthorized unless api_token

    api_token.touch_usage!(ip: request.remote_ip)

    hook_type = params[:type]
    return head :unprocessable_entity unless hook_type.in?(%w[tmux git ping])

    payload = params.except(:token, :action, :controller).to_unsafe_h
    payload["_ip"] = request.remote_ip

    ProcessHookJob.perform_later(api_token.account_id, hook_type, payload, request.remote_ip)
    head :no_content
  end
end
