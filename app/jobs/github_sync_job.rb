class GithubSyncJob < ApplicationJob
  def perform(project)
    repo = project.github_repo
    return if repo.blank?

    client = GithubClient.new(repo)

    all_prs = sync_prs(project, client)
    all_prs += sync_merged_prs(project, client)
    discover_prs_from_branches(project, all_prs)
    sync_review_threads(project, client)
    sync_issues(project, client)
    discover_issues_from_branches(project, client)
  end

  private

  def sync_prs(project, client)
    prs = client.pr_list_open

    prs.each do |pr|
      item = project.work_items.find_or_initialize_by(branch_name: pr["headRefName"])
      item.title ||= pr["title"]
      item.gh_pr_number = pr["number"]
      item.gh_pr_state = pr["state"]&.downcase
      item.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
      item.gh_pr_base_branch = pr["baseRefName"]
      checks = derive_checks(pr["statusCheckRollup"])
      item.gh_pr_checks_state = checks[:state]
      item.gh_pr_checks_failed = checks[:failed]
      link_closing_issues(item, pr["closingIssuesReferences"])
      item.save!
    end

    prs
  end

  def sync_merged_prs(project, client)
    merged = client.pr_list_merged
    merged.each do |pr|
      item = project.work_items.find_by(branch_name: pr["headRefName"])
      next unless item
      next if item.gh_pr_state == "merged"

      item.gh_pr_number ||= pr["number"]
      item.gh_pr_state = pr["state"]&.downcase
      item.save!
    end

    merged
  end

  def sync_review_threads(project, client)
    items = project.work_items.active.where.not(gh_pr_number: nil)
    return if items.empty?

    pr_numbers = items.pluck(:gh_pr_number)
    counts = client.review_threads_batch(pr_numbers)

    items.each do |item|
      count = counts[item.gh_pr_number]
      item.update!(gh_pr_review_thread_count: count) unless count.nil?
    end
  end

  def sync_issues(project, client)
    issues = client.issue_list_open

    issues.each do |issue|
      item = find_item_for_issue(project, issue["number"])

      if item
        item.gh_issue_number = issue["number"]
        item.gh_issue_state = issue["state"]&.downcase
        item.title ||= issue["title"]
        item.save!
      else
        project.work_items.create!(
          title: issue["title"],
          gh_issue_number: issue["number"],
          gh_issue_state: issue["state"]&.downcase
        )
      end
    end
  end

  def find_item_for_issue(project, issue_number)
    item = project.work_items.find_by(gh_issue_number: issue_number)
    return item if item

    project.work_items.where("branch_name LIKE ?", "#{issue_number}-%").first
  end

  def discover_prs_from_branches(project, all_prs)
    pr_by_branch = all_prs.index_by { |pr| pr["headRefName"] }

    project.work_items.active.where(gh_pr_number: nil).where.not(branch_name: nil).find_each do |item|
      pr = pr_by_branch[item.branch_name]
      next if pr.blank?

      item.gh_pr_number = pr["number"]
      item.gh_pr_state = pr["state"]&.downcase
      item.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
      item.gh_pr_base_branch = pr["baseRefName"]
      link_closing_issues(item, pr["closingIssuesReferences"])
      item.save!
    end
  end

  def discover_issues_from_branches(project, client)
    project.work_items.active.where(gh_issue_number: nil).where.not(branch_name: nil).find_each do |item|
      issue_number = item.branch_name[/\A(\d+)-/, 1]&.to_i
      next unless issue_number

      issue = client.issue_view(issue_number)
      next if issue.blank?

      item.update!(
        gh_issue_number: issue["number"],
        gh_issue_state: issue["state"]&.downcase
      )
    end
  end

  def derive_checks(rollup)
    contexts = rollup.is_a?(Array) ? rollup : rollup&.dig("contexts")
    return {} if contexts.blank?

    # Deduplicate by name — keep the latest (last) entry for each check
    by_name = {}
    contexts.each { |c| by_name[c["name"]] = c }
    checks = by_name.values

    failed = checks.select { |c| c["conclusion"]&.downcase == "failure" }.map { |c| c["name"] }
    state = if failed.any?
              "failure"
            elsif checks.any? { |c| c["status"]&.downcase != "completed" }
              "pending"
            else
              "success"
            end

    { state: state, failed: failed.join(", ").presence }
  end

  def link_closing_issues(item, closing_refs)
    return if closing_refs.blank?

    first_issue = closing_refs.first
    return unless first_issue

    item.gh_issue_number ||= first_issue["number"]
    item.gh_issue_state ||= first_issue["state"]&.downcase
  end
end
