Given("a prioritized work item {string} at position {int}") do |title, position|
  @project.work_items.create!(title: title, priority_position: position)
end

Given("a prioritized work item {string} with branch {string} at position {int}") do |title, branch, position|
  item = @project.work_items.create!(title: title, priority_position: position)
  item.branches.create!(project: @project, branch_name: branch)
end

Given("a prioritized work item {string} with branch {string} and PR {int} and issue {int}") do |title, branch, pr, issue|
  item = @project.work_items.create!(
    title: title,
    gh_issue_number: issue,
    gh_issue_state: "open",
    priority_position: 1
  )
  item.branches.create!(
    project: @project,
    branch_name: branch,
    gh_pr_number: pr,
    gh_pr_state: "open",
    gh_pr_review_decision: "approved"
  )
end

Given("an unprioritized work item {string}") do |title|
  @project.work_items.create!(title: title)
end

Given("an unprioritized work item {string} with branch {string}") do |title, branch|
  item = @project.work_items.create!(title: title)
  item.branches.create!(project: @project, branch_name: branch, worktree_path: "/work/#{branch}")
  item.refresh_importance_score!
end

Given("a child work item {string} with branch {string} under {string}") do |title, branch, parent_title|
  parent = WorkItem.find_by!(title: parent_title)
  item = @project.work_items.create!(
    title: title,
    parent: parent,
    priority_position: nil
  )
  item.branches.create!(project: @project, branch_name: branch)
end

Then("the prioritized list should have {int} work item(s)") do |count|
  assert_selector "[data-testid='prioritized-list'] [data-testid='work-item-row']", count: count
end

Then("the unprioritized list should have {int} work item(s)") do |count|
  assert_selector "[data-testid='unprioritized-list'] [data-testid='work-item-row']", count: count
end

Then("the prioritized list should have {int} move up button(s)") do |count|
  within "[data-testid='work-items-table']" do
    assert_selector "button[data-action='click->sortable#moveUp']", count: count
  end
end

Then("the prioritized list should have {int} move down button(s)") do |count|
  within "[data-testid='work-items-table']" do
    assert_selector "button[data-action='click->sortable#moveDown']", count: count
  end
end

Then("the prioritized list should have {int} demote button(s)") do |count|
  within "[data-testid='work-items-table']" do
    assert_selector "button[data-action='click->sortable#demote']", count: count
  end
end

Then("the unprioritized list should have {int} promote button(s)") do |count|
  within "[data-testid='unprioritized-table']" do
    assert_selector "button[data-action='click->sortable#promote']", count: count
  end
end

Then("the unprioritized list should have no move up buttons") do
  within "[data-testid='unprioritized-table']" do
    assert_no_selector "button[data-action='click->sortable#moveUp']"
  end
end

Then("the unprioritized list should have no move down buttons") do
  within "[data-testid='unprioritized-table']" do
    assert_no_selector "button[data-action='click->sortable#moveDown']"
  end
end

When("I click move down on the first prioritized item") do
  within "[data-testid='work-items-table']" do
    all("[data-testid='work-item-row']")[0].find("button[data-action='click->sortable#moveDown']").click
  end
end

When("I click move up on the second prioritized item") do
  within "[data-testid='work-items-table']" do
    all("[data-testid='work-item-row']")[1].find("button[data-action='click->sortable#moveUp']").click
  end
end

Then("{string} should appear before {string} in the prioritized list") do |first_title, second_title|
  within "[data-testid='work-items-table']" do
    rows = all("[data-testid='work-item-row']")
    first_text = rows[0].text
    second_text = rows[1].text
    assert first_text.include?(first_title), "Expected first row to contain '#{first_title}', got: #{first_text}"
    assert second_text.include?(second_title), "Expected second row to contain '#{second_title}', got: #{second_text}"
  end
end

When("I click promote on the first unprioritized item") do
  within "[data-testid='unprioritized-table']" do
    find("button[data-action='click->sortable#promote']").click
  end
end

When("I click demote on the first prioritized item") do
  within "[data-testid='work-items-table']" do
    all("button[data-action='click->sortable#demote']").first.click
  end
end

Then("I should see a stack indicator {string}") do |indicator|
  assert_selector "[data-testid='stack-indicator']", text: indicator
end

Then("the child row should not have sort controls") do
  child_row = find("[data-testid='stack-indicator']").ancestor("tr")
  within child_row do
    assert_no_selector "[data-drag-handle]"
    assert_no_selector "button[data-action='click->sortable#moveUp']"
    assert_no_selector "button[data-action='click->sortable#moveDown']"
    assert_no_selector "button[data-action='click->sortable#promote']"
    assert_no_selector "button[data-action='click->sortable#demote']"
  end
end

Then("the parent row should have a drag handle") do
  parent = WorkItem.find_by!(title: "Parent Feature")
  parent_row = find("tr[data-id='#{parent.id}']")
  within parent_row do
    assert_selector "[data-drag-handle]"
  end
end

Then("the PR link should point to {string}") do |url|
  pr_link = find("[data-testid='pr-link']")
  assert_equal url, pr_link[:href]
  assert_equal "_blank", pr_link[:target]
end

Then("the issue link should point to {string}") do |url|
  issue_link = find("[data-testid='issue-link']")
  assert_equal url, issue_link[:href]
  assert_equal "_blank", issue_link[:target]
end

When("I click on the title {string}") do |title|
  find("span[data-inline-edit-target='display']", text: title).click
end

Then("I should see an inline edit input with value {string}") do |value|
  input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
  assert_equal value, input.value
end

When("I clear the input and type {string} and press Enter") do |text|
  input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
  input.send_keys([:control, "a"], text, :enter)
end

When("I clear the input and type {string} and press Escape") do |text|
  input = find("input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']")
  input.send_keys([:control, "a"], text, :escape)
end

Then("I should see {string} as the displayed title") do |title|
  assert_selector "span[data-inline-edit-target='display']", text: title
  assert_no_selector "input[data-action='keydown->inline-edit#keydown blur->inline-edit#save']"
end

Then("the work item title should be {string} in the database") do |title|
  # Wait for async save to complete for Enter case
  if title != WorkItem.last.title
    assert_selector "[data-inline-edit-saved]"
  end
  assert_equal title, WorkItem.last.reload.title
end

Then("I should not see a work items table") do
  assert_no_selector "[data-testid='work-items-table']"
end

# --- Status column steps ---

Given("a prioritized work item {string} with PR state {string} at position {int}") do |title, pr_state, position|
  item = @project.work_items.create!(
    title: title,
    priority_position: position
  )
  item.branches.create!(
    project: @project,
    branch_name: "branch-#{title.parameterize}",
    gh_pr_number: 99,
    gh_pr_state: pr_state
  )
end

Given("an unprioritized work item {string} with issue state {string}") do |title, issue_state|
  @project.work_items.create!(
    title: title,
    gh_issue_number: 50,
    gh_issue_state: issue_state
  )
end

Given("an unprioritized work item {string} with branch {string} and PR number {int}") do |title, branch, pr|
  item = @project.work_items.create!(title: title)
  item.branches.create!(
    project: @project,
    branch_name: branch,
    gh_pr_number: pr,
    gh_pr_state: "open"
  )
  item.refresh_importance_score!
end

Given("an unprioritized work item {string} with branch {string} and worktree {string}") do |title, branch, worktree|
  item = @project.work_items.create!(title: title)
  item.branches.create!(
    project: @project,
    branch_name: branch,
    worktree_path: worktree
  )
  item.refresh_importance_score!
end

Then("I should see status {string} for {string}") do |status, title|
  item = WorkItem.find_by!(title: title)
  within "#work_item_#{item.id}_status" do
    assert_text status
  end
end

# --- Tmux session steps ---

Given("tmux sessions are active for {string}") do |title|
  item = @project.work_items.find_by!(title: title)
  item.branches.each do |branch|
    branch.update!(worktree_path: "/work/#{branch.branch_name}") if branch.worktree_path.blank?
    branch.update!(tmux_session: "session-#{item.id}")
  end
  TmuxSyncJob.define_method(:perform) { |_project| }
end

# --- Stack fold steps ---

When("I click the fold toggle") do
  find("[data-stack-fold-target='toggle']").click
end

# --- Pagination steps ---

Then("I should see pagination") do
  assert_selector "[data-testid='pagination']"
end

Then("I should not see pagination") do
  assert_no_selector "[data-testid='pagination']"
end

When("I click next page") do
  within "[data-testid='pagination']" do
    click_link "→"
  end
end

# --- Importance score sorting steps ---

Then("{string} should appear before {string} in the unprioritized list") do |first_title, second_title|
  within "[data-testid='unprioritized-table']" do
    rows = all("[data-testid='work-item-row']")
    texts = rows.map(&:text)
    first_idx = texts.index { |t| t.include?(first_title) }
    second_idx = texts.index { |t| t.include?(second_title) }
    assert first_idx < second_idx,
      "Expected '#{first_title}' (row #{first_idx}) before '#{second_title}' (row #{second_idx})"
  end
end
