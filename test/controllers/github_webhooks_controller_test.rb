require "test_helper"

class GithubWebhooksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include TestAccountHelper

  setup do
    @project = create_project(path: "/work/test-repo", github_repo: "Org/test-repo", forge: "github", webhook_secret: "test-secret")
  end

  test "returns 404 for unknown project" do
    post "/webhooks/github/999", params: "{}", headers: valid_headers("{}")
    assert_response :not_found
  end

  test "returns 401 for invalid signature" do
    post "/webhooks/github/#{@project.id}",
      params: "{}",
      headers: { "Content-Type" => "application/json", "X-Hub-Signature-256" => "sha256=invalid", "X-GitHub-Event" => "ping" }
    assert_response :unauthorized
  end

  test "returns 401 when no signature header" do
    post "/webhooks/github/#{@project.id}",
      params: "{}",
      headers: { "Content-Type" => "application/json", "X-GitHub-Event" => "ping" }
    assert_response :unauthorized
  end

  test "returns 204 and enqueues job for valid signature" do
    body = '{"zen":"Keep it logically awesome."}'

    assert_enqueued_with(job: ProcessGithubWebhookJob) do
      post "/webhooks/github/#{@project.id}",
        params: body,
        headers: valid_headers(body).merge("X-GitHub-Event" => "ping")
    end

    assert_response :no_content
  end

  test "enqueues job with correct arguments for pull_request event" do
    body = '{"action":"opened","pull_request":{"number":1}}'

    assert_enqueued_with(job: ProcessGithubWebhookJob, args: [@project.id, "pull_request", JSON.parse(body)]) do
      post "/webhooks/github/#{@project.id}",
        params: body,
        headers: valid_headers(body).merge("X-GitHub-Event" => "pull_request")
    end
  end

  private

  def valid_headers(body)
    sig = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', 'test-secret', body)}"
    { "Content-Type" => "application/json", "X-Hub-Signature-256" => sig }
  end
end
