class ProcessGithubWebhookJob < ApplicationJob
  def perform(project_id, event_type, payload)
    @project = Project.find(project_id)
    @actions = []

    case event_type
    when "pull_request"    then handle_pull_request(payload)
    when "issues"          then handle_issues(payload)
    when "check_suite"     then handle_check_suite(payload)
    when "check_run"       then handle_check_run(payload)
    when "pull_request_review" then handle_review(payload)
    when "ping"            then @actions << "Webhook configured successfully"
    else                        @actions << "Ignored event: #{event_type}"
    end

    log_event(event_type)
    WorkItem.refresh_importance_scores!(@project.work_items.active)
    Turbo::StreamsChannel.broadcast_refresh_to(@project.account)
  end

  private

  def handle_pull_request(payload)
    pr = payload["pull_request"]
    branch_name = pr["head"]["ref"]
    action = payload["action"]

    wib = find_or_create_branch(branch_name, title: pr["title"])

    wib.gh_pr_number = pr["number"]
    wib.gh_pr_state = pr["merged"] ? "merged" : pr["state"]
    wib.gh_pr_review_decision = pr.dig("review_decision")&.downcase
    wib.gh_pr_base_branch = pr.dig("base", "ref")

    if wib.changed?
      wib.save!
      @actions << "#{action} PR ##{pr['number']} [#{pr['title']}] on #{branch_name}"
    end

    link_closing_issues(wib.work_item, pr)
  end

  def handle_issues(payload)
    issue = payload["issue"]
    action = payload["action"]
    issue_number = issue["number"]
    state = issue["state"]

    item = @project.work_items.find_by(gh_issue_number: issue_number)
    if item
      item.update!(gh_issue_state: state)
      @actions << "#{action} issue ##{issue_number} → #{state}"
    else
      @actions << "Ignored issue ##{issue_number} (no matching work item)"
    end
  end

  def handle_check_suite(payload)
    check_suite = payload["check_suite"]
    return unless payload["action"] == "completed"

    branch_name = check_suite.dig("head_branch")
    wib = @project.work_item_branches.find_by(branch_name: branch_name)
    return unless wib

    conclusion = check_suite["conclusion"]
    state = case conclusion
            when "success" then "success"
            when "failure", "timed_out" then "failure"
            else "pending"
            end

    if wib.gh_pr_checks_state != state
      wib.update!(gh_pr_checks_state: state)
      @actions << "Check suite #{conclusion} on #{branch_name}"
    end
  end

  def handle_check_run(payload)
    check_run = payload["check_run"]
    return unless payload["action"] == "completed"

    branch_name = check_run.dig("check_suite", "head_branch")
    wib = @project.work_item_branches.find_by(branch_name: branch_name)
    return unless wib

    if check_run["conclusion"] == "failure"
      failed = [wib.gh_pr_checks_failed, check_run["name"]].compact.join(", ")
      wib.update!(gh_pr_checks_state: "failure", gh_pr_checks_failed: failed)
      @actions << "Check run '#{check_run['name']}' failed on #{branch_name}"
    end
  end

  def handle_review(payload)
    return unless payload["action"] == "submitted"

    pr = payload["pull_request"]
    branch_name = pr["head"]["ref"]
    wib = @project.work_item_branches.find_by(branch_name: branch_name)
    return unless wib

    review_state = payload.dig("review", "state")&.downcase
    decision = case review_state
               when "approved" then "approved"
               when "changes_requested" then "changes_requested"
               else nil
               end

    if decision && wib.gh_pr_review_decision != decision
      wib.update!(gh_pr_review_decision: decision)
      @actions << "Review #{decision} on PR ##{pr['number']}"
    end
  end

  def find_or_create_branch(branch_name, title: nil)
    wib = @project.work_item_branches.find_by(branch_name: branch_name)
    unless wib
      item_title = title || branch_name.sub(/\A\d+-/, "").titleize
      item = @project.work_items.create!(title: item_title)
      wib = item.branches.create!(project: @project, branch_name: branch_name)
      @actions << "Created WI##{item.id} [#{item_title}] for branch #{branch_name}"
    end
    wib
  end

  def link_closing_issues(item, pr_payload)
    # GitHub webhook doesn't include closingIssuesReferences directly.
    # Extract issue numbers from PR body if present.
    body = pr_payload["body"] || ""
    body.scan(/(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?)\s+#(\d+)/i).flatten.each do |issue_num|
      num = issue_num.to_i
      next if item.gh_issue_number == num

      item.update!(gh_issue_number: num, gh_issue_state: "open") if item.gh_issue_number.nil?
      @actions << "Linked issue ##{num} to WI##{item.id}"
    end
  end

  def log_event(event_type)
    return unless @project.account

    event = HookEvent.create!(
      account: @project.account,
      project: @project,
      hook_type: "github",
      source_ip: nil,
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
end
