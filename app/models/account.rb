class Account < ApplicationRecord
  has_many :projects, dependent: :destroy
  has_many :work_items, through: :projects
  has_many :api_tokens, dependent: :destroy
  has_many :hook_events, dependent: :destroy

  encrypts :github_token

  def self.current
    first_or_create!
  end

  def resolve_github_username!
    return github_username if github_username.present?
    return nil if github_token.blank?

    uri = URI("https://api.github.com/user")
    req = Net::HTTP::Get.new(uri)
    req["Authorization"] = "Bearer #{github_token}"
    req["Accept"] = "application/vnd.github+json"

    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 10) { |http| http.request(req) }
    return nil unless response.is_a?(Net::HTTPSuccess)

    data = JSON.parse(response.body)
    update!(github_username: data["login"])
    github_username
  rescue JSON::ParserError, Net::OpenTimeout, Net::ReadTimeout, SocketError
    nil
  end
end
