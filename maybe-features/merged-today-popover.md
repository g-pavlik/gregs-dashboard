# "Merged Today" Popover

## Context

Quick way to see PRs merged today — a small button in the header next to the settings cog that opens a popover listing today's merged PRs with links. Click outside to dismiss.

No `merged_at` field exists on WorkItem, and the sync only fetches open PRs. Query `gh` on-demand when the popover opens via a Turbo Frame that renders server-side HTML.

## Plan

### 1. Controller action + partial

**Modify: `app/controllers/dashboard_controller.rb`**

Add a `merged_today` action that queries `gh`, filters to today, renders a Turbo Frame with the partial:

```ruby
def merged_today
  repo = @project.github_repo
  json = `gh pr list --author @me --state merged --limit 50 --json number,title,headRefName,mergedAt --repo #{Shellwords.escape(repo)} 2>/dev/null`
  all_prs = JSON.parse(json) rescue []
  @merged_prs = all_prs.select { |pr| Date.parse(pr["mergedAt"]) == Date.today }
  @github_repo = repo
end
```

**New: `app/views/dashboard/merged_today.html.erb`**

Wrapped in `<turbo-frame id="merged-today-content">`. Lists PRs or shows "No PRs merged today". Each PR shows `#number`, title as a link to GitHub.

**Modify: `config/routes.rb`**

```ruby
get "dashboard/merged_today", to: "dashboard#merged_today"
```

### 2. Stimulus controller (popover only — no fetching)

**New: `app/javascript/controllers/popover_controller.js`**

Minimal: toggle visibility, close on outside click or Escape. The Turbo Frame handles loading content — the controller just shows/hides the panel.

- `toggle()`: remove `hidden` from panel, set `src` on the turbo-frame to trigger lazy load
- Close on click outside (check `!this.element.contains(event.target)`)
- Close on Escape

### 3. Header button + popover markup

**Modify: `app/views/layouts/application.html.erb`**

Add button left of settings cog. Panel contains a `<turbo-frame id="merged-today-content" src="" loading="lazy">` — empty initially, `src` set by Stimulus on toggle to `/dashboard/merged_today`.

Use the existing `pr_merged_icon` SVG path at 20x20 in white.

### 4. Layout note

The `merged_today` action renders with `layout: false` since it's a Turbo Frame response — only the frame content is needed.

## Files

| File | Action |
|---|---|
| `app/controllers/dashboard_controller.rb` | Add `merged_today` action |
| `app/views/dashboard/merged_today.html.erb` | New — Turbo Frame with PR list |
| `config/routes.rb` | Add `GET /dashboard/merged_today` |
| `app/javascript/controllers/popover_controller.js` | New — toggle/dismiss popover |
| `app/views/layouts/application.html.erb` | Add button + popover in header |
