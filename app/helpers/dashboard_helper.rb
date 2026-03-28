module DashboardHelper
  def pr_state_class(item)
    case item.gh_pr_state
    when "open" then "text-state-open"
    when "merged" then "text-state-merged"
    when "closed" then "text-state-closed"
    else "text-state-neutral"
    end
  end

  def issue_state_class(item)
    case item.gh_issue_state
    when "open" then "text-state-open"
    when "closed" then "text-text-secondary"
    else "text-state-neutral"
    end
  end

  def work_item_status(item)
    if item.gh_pr_state == "merged"
      tag.span("Merged", class: "text-state-merged")
    elsif item.gh_pr_state == "open"
      tag.span("PR Open", class: "text-state-open")
    elsif item.gh_issue_state == "open"
      tag.span("In Progress", class: "text-state-progress")
    elsif item.branch_name.present?
      tag.span("Branch", class: "text-state-neutral")
    else
      tag.span("—", class: "text-text-muted")
    end
  end
end
