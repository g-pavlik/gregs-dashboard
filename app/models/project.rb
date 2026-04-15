class Project < ApplicationRecord
  belongs_to :account
  has_many :work_items, dependent: :destroy
  has_many :work_item_branches, dependent: :destroy

  validates :name, presence: true
  validates :path, presence: true

  def self.current
    Account.current.projects.first_or_initialize(name: "My Project")
  end

  def main_branch
    self[:main_branch].presence || (path.present? ? detect_main_branch : nil)
  end

  def github_repo
    self[:github_repo].presence || (path.present? ? detect_github_repo : nil)
  end

  def generate_webhook_secret!
    update!(webhook_secret: SecureRandom.hex(32))
  end

  def verify_webhook_signature(payload_body, signature_header)
    return false if webhook_secret.blank? || signature_header.blank?
    expected = "sha256=#{OpenSSL::HMAC.hexdigest('SHA256', webhook_secret, payload_body)}"
    Rack::Utils.secure_compare(expected, signature_header)
  end

  private

  # DEPRECATED: Remove when local dev instance is retired (SaaS-only).
  # Use the persisted main_branch column instead.
  def detect_main_branch
    dir = File.expand_path(path)
    return nil unless File.directory?(File.join(dir, ".git"))

    escaped = Shellwords.escape(dir)

    # Try remote HEAD first
    output = `git -C #{escaped} symbolic-ref refs/remotes/origin/HEAD 2>/dev/null`.strip
    return output.sub("refs/remotes/origin/", "") if output.present?

    # Fallback: check remote branches
    remote_refs = `git -C #{escaped} branch -r 2>/dev/null`.strip
    return "main" if remote_refs.include?("origin/main")
    return "master" if remote_refs.include?("origin/master")

    # Fallback: check local branches (no remote configured)
    local_refs = `git -C #{escaped} branch 2>/dev/null`.strip
    return "main" if local_refs.match?(/\bmain\b/)
    return "master" if local_refs.match?(/\bmaster\b/)

    nil
  end

  # DEPRECATED: Remove when local dev instance is retired (SaaS-only).
  # Use the persisted github_repo column instead.
  def detect_github_repo
    dir = File.expand_path(path)
    return nil unless File.directory?(File.join(dir, ".git"))

    escaped = Shellwords.escape(dir)
    url = `git -C #{escaped} remote get-url origin 2>/dev/null`.strip
    return nil if url.blank?

    case url
    when %r{github\.com[:/](.+?)(?:\.git)?$}
      $1
    end
  end
end
