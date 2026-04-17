class Project < ApplicationRecord
  belongs_to :account
  has_many :work_items, dependent: :destroy
  has_many :work_item_branches, dependent: :destroy

  scope :visible, -> { where(visible: true) }

  FORGE_HOSTS = {
    "github.com" => "github",
    "gitlab.com" => "gitlab"
  }.freeze

  # Extract org/repo from any SSH or HTTPS git remote URL
  def self.extract_repo_id(url)
    case url
    when %r{[:/]([^/]+/[^/]+?)(?:\.git)?$} then $1
    end
  end

  # Keep for backwards compat — extracts org/repo only from GitHub remotes
  def self.extract_github_repo(url)
    case url
    when %r{github\.com[:/](.+?)(?:\.git)?$} then $1
    end
  end

  def self.extract_forge(url)
    FORGE_HOSTS.each do |host, forge|
      return forge if url&.include?(host)
    end
    nil
  end

  def self.find_or_create_from_hook(account:, repo_path: nil, remote_url: nil)
    repo_id = extract_repo_id(remote_url) if remote_url.present?
    return nil if repo_id.blank?

    project = account.projects.find_or_initialize_by(github_repo: repo_id)
    project.path ||= repo_path
    project.main_branch ||= "main"
    project.forge ||= extract_forge(remote_url)
    project.save! if project.new_record? || project.changed?
    project
  end

  def name
    github_repo.presence || (path.present? ? File.basename(path) : "Unknown Project")
  end

  def short_name
    github_repo.present? ? github_repo.split("/").last : name
  end

  def github?
    forge == "github"
  end

  def gitlab?
    forge == "gitlab"
  end

  def forge_client
    case forge
    when "github"
      return nil if account.github_token.blank?
      GithubClient.new(github_repo, token: account.github_token, username: account.github_username)
    when "gitlab"
      return nil if account.gitlab_token.blank?
      GitlabClient.new(github_repo, token: account.gitlab_token, username: account.gitlab_username)
    end
  end

  def generate_webhook_secret!
    update!(webhook_secret: SecureRandom.hex(32))
  end

  def verify_webhook_signature(payload_body, signature_header)
    return false if webhook_secret.blank? || signature_header.blank?
    expected = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', webhook_secret, payload_body)}"
    Rack::Utils.secure_compare(expected, signature_header)
  end
end
