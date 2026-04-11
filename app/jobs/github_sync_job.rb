class GithubSyncJob < ApplicationJob
  def perform(project)
    repo = project.github_repo
    return if repo.blank?

    account = project.account
    return if account.github_token.blank?

    username = account.resolve_github_username!
    return if username.blank?

    @actions = []
    client = GithubClient.new(repo, token: account.github_token, username: username)

    all_prs = sync_prs(project, client)
    all_prs += sync_merged_prs(project, client)
    discover_prs_from_branches(project, all_prs)
    sync_review_threads(project, client)
    sync_issues(project, client)
    discover_issues_from_branches(project, client)

    log_poll_event(account, project)
  end

  private

  def sync_prs(project, client)
    prs = client.pr_list_open

    prs.each do |pr|
      wibs = project.work_item_branches.where(branch_name: pr["headRefName"])

      if wibs.empty?
        item = project.work_items.create!(title: pr["title"])
        wibs = [item.branches.create!(project: project, branch_name: pr["headRefName"])]
        @actions << "Created WI##{item.id} [#{pr['title']}] from PR ##{pr['number']}"
      end

      wibs.each do |wib|
        wib.gh_pr_number = pr["number"]
        wib.gh_pr_state = pr["state"]&.downcase
        wib.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
        wib.gh_pr_base_branch = pr["baseRefName"]
        checks = derive_checks(pr["statusCheckRollup"])
        wib.gh_pr_checks_state = checks[:state]
        wib.gh_pr_checks_failed = checks[:failed]
        link_closing_issues(wib.work_item, pr["closingIssuesReferences"])
        @actions << "Updated PR ##{pr['number']} on #{wib.branch_name}" if wib.changed?
        wib.save!
        wib.work_item.save! if wib.work_item.changed?
      end
    end

    prs
  end

  def sync_merged_prs(project, client)
    merged = client.pr_list_merged
    merged.each do |pr|
      wibs = project.work_item_branches.where(branch_name: pr["headRefName"])
      wibs.each do |wib|
        next if wib.gh_pr_state == "merged"
        next if wib.gh_pr_state == "open" && wib.gh_pr_number != pr["number"]

        wib.gh_pr_number ||= pr["number"]
        wib.gh_pr_state = pr["state"]&.downcase
        @actions << "PR ##{pr['number']} merged on #{wib.branch_name}" if wib.changed?
        wib.save!
      end
    end

    merged
  end

  def sync_review_threads(project, client)
    wibs = project.work_item_branches
      .joins(:work_item).where(work_items: { archived: false })
      .where.not(gh_pr_number: nil)
    return if wibs.empty?

    pr_numbers = wibs.pluck(:gh_pr_number).uniq
    counts = client.review_threads_batch(pr_numbers)

    wibs.each do |wib|
      count = counts[wib.gh_pr_number]
      wib.update!(gh_pr_review_thread_count: count) unless count.nil?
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
        item = project.work_items.create!(
          title: issue["title"],
          gh_issue_number: issue["number"],
          gh_issue_state: issue["state"]&.downcase
        )
        @actions << "Created WI##{item.id} from issue ##{issue['number']}"
      end
    end
  end

  def find_item_for_issue(project, issue_number)
    item = project.work_items.find_by(gh_issue_number: issue_number)
    return item if item

    wib = project.work_item_branches.where("branch_name LIKE ?", "#{issue_number}-%").first
    wib&.work_item
  end

  def discover_prs_from_branches(project, all_prs)
    pr_by_branch = all_prs.index_by { |pr| pr["headRefName"] }

    project.work_item_branches
      .joins(:work_item).where(work_items: { archived: false })
      .where(gh_pr_number: nil).where.not(branch_name: nil).find_each do |wib|

      pr = pr_by_branch[wib.branch_name]
      next if pr.blank?

      wib.gh_pr_number = pr["number"]
      wib.gh_pr_state = pr["state"]&.downcase
      wib.gh_pr_review_decision = pr["reviewDecision"]&.downcase.presence
      wib.gh_pr_base_branch = pr["baseRefName"]
      link_closing_issues(wib.work_item, pr["closingIssuesReferences"])
      wib.save!
      wib.work_item.save! if wib.work_item.changed?
    end
  end

  def discover_issues_from_branches(project, client)
    project.work_items.active.where(gh_issue_number: nil).includes(:branches).find_each do |item|
      branch = item.branches.first
      next unless branch

      issue_number = branch.branch_name[/\A(\d+)-/, 1]&.to_i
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

    by_name = {}
    contexts.each { |c| by_name[c["name"]] = c }
    checks = by_name.values

    failed = checks.select { |c| c["conclusion"]&.downcase == "failure" }.map { |c| c["name"] }
    state = if checks.any? { |c| c["status"]&.downcase != "completed" }
              "pending"
            elsif failed.any?
              "failure"
            else
              "success"
            end

    { state: state, failed: failed.join(", ").presence }
  end

  def log_poll_event(account, project)
    @actions << "No changes" if @actions.empty?

    event = HookEvent.create!(
      account: account,
      project: project,
      hook_type: "github_poll",
      status: "ok",
      actions: @actions.to_json
    )

    Turbo::StreamsChannel.broadcast_prepend_to(
      "hook_events",
      target: "hook_events",
      partial: "hook_events/event_row",
      locals: { event: event }
    )
  end

  def link_closing_issues(item, closing_refs)
    return if closing_refs.blank?

    first_issue = closing_refs.first
    return unless first_issue

    item.gh_issue_number ||= first_issue["number"]
    item.gh_issue_state ||= first_issue["state"]&.downcase
  end
end
