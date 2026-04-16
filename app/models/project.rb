class Project < ApplicationRecord
  belongs_to :account
  has_many :work_items, dependent: :destroy
  has_many :work_item_branches, dependent: :destroy

  scope :visible, -> { where(visible: true) }

  def self.extract_github_repo(url)
    case url
    when %r{github\.com[:/](.+?)(?:\.git)?$} then $1
    end
  end

  def self.find_or_create_from_hook(account:, repo_path: nil, remote_url: nil)
    github_repo = extract_github_repo(remote_url) if remote_url.present?
    return nil if github_repo.blank?

    project = account.projects.find_or_initialize_by(github_repo: github_repo)
    project.path ||= repo_path
    project.main_branch ||= "main"
    project.save! if project.new_record? || project.changed?
    project
  end

  def name
    github_repo.presence || (path.present? ? File.basename(path) : "Unknown Project")
  end

  def short_name
    github_repo.present? ? github_repo.split("/").last : name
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
