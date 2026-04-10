class GithubWebhooksController < ActionController::API
  def receive
    project = Project.find_by(id: params[:project_id])
    return head :not_found unless project

    payload_body = request.body.read
    signature = request.headers["X-Hub-Signature-256"]

    unless project.verify_webhook_signature(payload_body, signature)
      return head :unauthorized
    end

    event_type = request.headers["X-GitHub-Event"]
    payload = JSON.parse(payload_body)

    ProcessGithubWebhookJob.perform_later(project.id, event_type, payload)
    head :no_content
  end
end
