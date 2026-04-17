module DashboardHelper
  def work_item_cell(item, cell_name, **td_attrs, &block)
    td_id = "work_item_#{item.id}_#{cell_name}"
    content_tag(:td, id: td_id, **td_attrs, &block)
  end

  def pr_state_class(branch)
    case branch.gh_pr_state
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

  def forge_pr_url(item, branch)
    case item.project.forge
    when "github" then "https://github.com/#{item.project.github_repo}/pull/#{branch.gh_pr_number}"
    when "gitlab" then "https://gitlab.com/#{item.project.github_repo}/-/merge_requests/#{branch.gh_pr_number}"
    end
  end

  def forge_issue_url(item)
    case item.project.forge
    when "github" then "https://github.com/#{item.project.github_repo}/issues/#{item.gh_issue_number}"
    when "gitlab" then "https://gitlab.com/#{item.project.github_repo}/-/issues/#{item.gh_issue_number}"
    end
  end

  def work_item_done?(item)
    item.status_key.in?(%w[merged closed])
  end

  def work_item_status(item)
    key = item.status_key
    case key
    when "merged"
      tag.span(class: "inline-flex items-center gap-1 text-state-merged") do
        pr_merged_icon + tag.span(item.status_label)
      end
    when "closed"
      icon = item.display_pr_state == "closed" ? pr_closed_icon : issue_closed_icon
      tag.span(class: "inline-flex items-center gap-1 text-state-closed") do
        icon + tag.span(item.status_label)
      end
    when "pr_open"
      tag.span(item.status_label, class: "text-state-open")
    when "new"
      tag.span(item.status_label, class: "text-state-progress")
    when "branch"
      tag.span(item.status_label, class: "text-state-neutral")
    else
      tag.span("—", class: "text-text-muted")
    end
  end

  private

  def pr_merged_icon
    tag.svg(xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 16 16", width: "16", height: "16", fill: "currentColor", class: "inline-block") do
      tag.path(d: "M5.45 5.154A4.25 4.25 0 0 0 9.25 7.5h1.378a2.251 2.251 0 1 1 0 1.5H9.25A5.734 5.734 0 0 1 5 7.123v3.505a2.25 2.25 0 1 1-1.5 0V5.372a2.25 2.25 0 1 1 1.95-.218ZM4.25 13.5a.75.75 0 1 0 0-1.5.75.75 0 0 0 0 1.5Zm8.5-4.5a.75.75 0 1 0 0-1.5.75.75 0 0 0 0 1.5ZM5 4.25a.75.75 0 1 0-1.5 0 .75.75 0 0 0 1.5 0Z")
    end
  end

  def pr_closed_icon
    tag.svg(xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 16 16", width: "16", height: "16", fill: "currentColor", class: "inline-block") do
      tag.path(d: "M3.25 1A2.25 2.25 0 0 1 4 5.372v5.256a2.251 2.251 0 1 1-1.5 0V5.372A2.251 2.251 0 0 1 3.25 1Zm9.5 5.5a.75.75 0 1 1 0 1.5.75.75 0 0 1 0-1.5Zm2.25.75a2.25 2.25 0 1 0-4.5 0 2.25 2.25 0 0 0 4.5 0ZM3.25 12.5a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Zm0-10a.75.75 0 1 0 0 1.5.75.75 0 0 0 0-1.5Z") +
      tag.path(d: "m10.72 1.47 3 3L14.78 3.41 11.78.47l-1.06 1Zm-7 7 7-7L9.66.41l-7 7 1.06 1.06Z")
    end
  end

  def issue_closed_icon
    tag.svg(xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 16 16", width: "16", height: "16", fill: "currentColor", class: "inline-block") do
      tag.path(d: "M11.28 6.78a.75.75 0 0 0-1.06-1.06L7.25 8.69 5.78 7.22a.75.75 0 0 0-1.06 1.06l2 2a.75.75 0 0 0 1.06 0l3.5-3.5Z") +
      tag.path(fill_rule: "evenodd", d: "M16 8A8 8 0 1 1 0 8a8 8 0 0 1 16 0Zm-1.5 0a6.5 6.5 0 1 1-13 0 6.5 6.5 0 0 1 13 0Z", clip_rule: "evenodd")
    end
  end
end
