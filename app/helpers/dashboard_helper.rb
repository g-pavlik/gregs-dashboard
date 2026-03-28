module DashboardHelper
  def pr_state_class(item)
    case item.gh_pr_state
    when "open" then "text-green-400"
    when "merged" then "text-purple-400"
    when "closed" then "text-red-400"
    else "text-gray-400"
    end
  end

  def issue_state_class(item)
    case item.gh_issue_state
    when "open" then "text-green-400"
    when "closed" then "text-gray-500"
    else "text-gray-400"
    end
  end

  def work_item_status(item)
    if item.gh_pr_state == "merged"
      tag.span("Merged", class: "text-purple-400")
    elsif item.gh_pr_state == "open"
      tag.span("PR Open", class: "text-green-400")
    elsif item.gh_issue_state == "open"
      tag.span("In Progress", class: "text-blue-400")
    elsif item.branch_name.present?
      tag.span("Branch", class: "text-gray-400")
    else
      tag.span("—", class: "text-gray-600")
    end
  end
end
