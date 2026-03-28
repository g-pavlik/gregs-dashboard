class Project < ApplicationRecord
  has_many :work_items, dependent: :destroy

  validates :name, presence: true
  validates :path, presence: true

  def self.current
    first_or_initialize(name: "My Project")
  end

  def main_branch
    return nil if path.blank?
    @main_branch ||= detect_main_branch
  end

  private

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
end
