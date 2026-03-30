# Dev Dashboard — Specification

## Overview

A single-user Rails app that aggregates tmux sessions, git branches, GitHub issues, and GitHub PRs into a unified dashboard. It serves as both a human-readable view (browser) and a machine-readable state file (markdown export) that AI tools can consume.

**Stack:**
- Ruby (latest stable) / Rails 8.x (latest stable)
- StimulusReflex + ActionCable (real-time)
- SQLite + Solid Queue (background jobs)
- Tailwind CSS + ViewComponent (Primer ViewComponents as design/architecture reference, not a dependency)
- Importmap (JS bundling)
- Minitest (testing)
- flake.nix for dependencies

**No auth.** Single user. Runs locally.

---

## Entities

### Project

- `path` — absolute path to the git repo root (not a worktree)
- `tmux_socket_path` — path to the tmux socket (e.g. `/tmp/nix-flake-tmux/tmux-1000/default`)
- `name` — derived from directory name, editable
- `main_branch` — derived at runtime from git (checks remote HEAD, then remote branches, then local branches)

A project is the top-level grouping. All work items belong to a project.

### WorkItem

An aggregate entity that accumulates detail over time. Can be seeded from any of:

- A **local checked-out branch** (from `git branch` / `git worktree list`)
- A **GitHub issue** assigned to the user
- A **GitHub PR** authored by the user

#### Fields

| Field | Source | Notes |
|---|---|---|
| `title` | User-editable, defaults to branch/issue/PR title | Short name for the table |
| `branch_name` | `git branch` / `git worktree list` | May be nil (issue-only items) |
| `worktree_path` | `git worktree list --porcelain` | Nil if branch not checked out in worktree |
| `tmux_session_active` | tmux API via socket | Boolean, derived at display time |
| `gh_issue_number` | GitHub API | Nil if no associated issue |
| `gh_issue_state` | GitHub API | open/closed |
| `gh_pr_number` | GitHub API | Nil if no PR yet |
| `gh_pr_state` | GitHub API | open/closed/merged |
| `gh_pr_review_decision` | GitHub API | approved/changes_requested/review_required |
| `gh_pr_base_branch` | GitHub API | For stack detection |
| `priority_position` | DB (acts_as_list or similar) | Ordinal. Null = unranked |
| `project_id` | FK to Project | |

#### Identity / Correlation

Work items are matched across sources using these signals (in priority order):

1. **Branch name prefix** — e.g. `123-some-feature` → issue #123
2. **PR closingIssuesReferences** — from `gh pr view --json closingIssuesReferences`
3. **`#123` references** in commits or PR body

When multiple signals converge on the same issue, they're merged into one WorkItem.

#### Lifecycle

[Rendered diagrams](https://gist.github.com/g-pavlik/786da2d2304b2082c74b8f7f0572de37) (keep gist in sync when updating these)

- **Has issue:** WorkItem closes when the issue closes
- **No issue:** WorkItem closes when the worktree is removed (branch pruned)
- Closed items move to an archive view, not deleted

```mermaid
stateDiagram-v2
    [*] --> Unranked: Branch/issue/PR discovered
    Unranked --> Ranked: User prioritizes
    Ranked --> Unranked: User demotes
    Ranked --> Done: PR merged/closed or issue closed
    Unranked --> Done: PR merged/closed or issue closed
    Done --> Archived: User clicks archive ✓
    Unranked --> Archived: No branch, no open issue/PR
    Archived --> Dangling: tmux session still active
    Dangling --> Archived: Session stopped
```

```mermaid
flowchart LR
    subgraph Sources
        B[git branch / worktree]
        I[GitHub issue]
        P[GitHub PR]
    end

    subgraph Correlation
        B -->|"123-feat → #123"| W[WorkItem]
        I -->|assigned to user| W
        P -->|closingIssuesReferences| W
    end

    subgraph Display
        W --> R[Ranked list]
        W --> U[Unranked list]
        W --> A[Archived]
        A -.->|active tmux| D[Dangling section]
    end
```

#### Importance Score (for sorting unranked items)

Below explicitly-prioritized items, unranked items sort by importance:

1. Base: local branch exists
2. Bump: branch is checked out in a worktree
3. Further bump: worktree path has an active tmux session

---

## Stack Detection (v1)

A PR is "stacked" when its base branch ≠ the project's main branch.

- The child PR's `gh_pr_base_branch` points to another WorkItem's branch
- Visualized as indented/nested rows under the parent in the table

---

## UI

### Design Tokens

All colors use semantic design tokens defined in `app/assets/tailwind/application.css` via Tailwind v4 `@theme`. Never use raw Tailwind color classes (e.g. `text-green-400`). Token categories: surface, border, text hierarchy, semantic state, indicator. When a new color is needed, check existing tokens first; if nothing fits, add a new token explicitly.

### Main View — Work Items Table

Sorted by: priority position (ranked first), then importance score (unranked below).

| Column | Content |
|---|---|
| Drag handle | For reordering priority |
| Title | Short name (editable inline) |
| tmux | Active indicator (green dot / grey dot) |
| PR | `—` if none, `#123` as link to GitHub if exists. Stacked PRs indented. |
| Issue | `—` if none, `#45` as link |
| Status | Derived: review state, draft, etc. |

Stacked PRs appear as indented child rows beneath their parent.

### Project Switcher

Sidebar or top nav to switch between projects. Simple — not over-engineered for v1.

---

## Data Flow

### Push-based updates (real-time)

| Event | Mechanism | Action |
|---|---|---|
| tmux session created/closed | tmux hook → `POST /hooks/tmux` | Update tmux_session_active, broadcast via ActionCable |
| PR created | `gh` shim in `~/.local/bin/gh` → `POST /hooks/gh_pr` | Create/update WorkItem with PR data, broadcast |
| Branch created/worktree added | git post-checkout hook or shim → `POST /hooks/git` | Create WorkItem or update worktree_path |

### Pull-based updates (polling fallback)

Solid Queue periodic job (every 5 minutes):

1. `git branch` / `git worktree list` per project → sync branches
2. `gh issue list --assignee @me --state open` → sync issues
3. `gh pr list --author @me --state open` → sync PRs
4. `tmux -S <socket> list-sessions` → sync tmux state
5. Run correlation logic to merge/update WorkItems
6. Broadcast changes via ActionCable

### tmux Access

The app accesses tmux via socket path stored on the Project record:

```ruby
`tmux -S #{project.tmux_socket_path} list-sessions -F '#{session_name}:#{session_path}'`
```

No need to enter `nix develop`. The socket at `/tmp/nix-flake-tmux/tmux-1000/default` is accessible from outside the nix shell.

---

## Hooks Detail

### tmux hooks

Set via `tmux set-hook` (in tmuxinator config or shell):

```bash
tmux set-hook -g session-created 'run-shell "curl -s -X POST http://localhost:3000/hooks/tmux -d \"event=created&session=#{session_name}\""'
tmux set-hook -g session-closed 'run-shell "curl -s -X POST http://localhost:3000/hooks/tmux -d \"event=closed&session=#{session_name}\""'
```

### gh shim (`~/.local/bin/gh`)

A script that:
1. Delegates to the real `gh` binary
2. If the command is `pr create`, parses the PR URL from stdout
3. POSTs to `http://localhost:3000/hooks/gh_pr` with the PR URL and branch

```bash
#!/usr/bin/env bash
REAL_GH="$(which -a gh | grep -v "$HOME/.local/bin" | head -1)"
output=$("$REAL_GH" "$@" 2>&1)
exit_code=$?
echo "$output"
if [[ "$1 $2" == "pr create" && $exit_code -eq 0 ]]; then
  pr_url=$(echo "$output" | grep -oP 'https://github.com/[^\s]+/pull/\d+')
  branch=$(git branch --show-current 2>/dev/null)
  curl -s -X POST http://localhost:3000/hooks/gh_pr \
    -d "pr_url=$pr_url&branch=$branch" &>/dev/null &
fi
exit $exit_code
```

### Fallback

If the app isn't running when a hook fires, the POST fails silently. The next polling cycle catches up. Acceptable for v1.

---

## Rails Architecture

```
app/
  models/
    project.rb
    work_item.rb
  controllers/
    dashboard_controller.rb       # Main view
    hooks_controller.rb           # POST endpoints for tmux/gh/git hooks
    projects_controller.rb        # CRUD for projects
  jobs/
    sync_all_job.rb               # Periodic full sync (Solid Queue)
    sync_branches_job.rb
    sync_github_job.rb
    sync_tmux_job.rb
  services/
    branch_sync_service.rb        # git branch / worktree parsing
    github_sync_service.rb        # gh CLI wrapper
    tmux_sync_service.rb          # tmux socket querying
    correlation_service.rb        # Match branches ↔ issues ↔ PRs
  reflexes/
    work_item_reflex.rb           # Drag-to-reorder, inline edit
  channels/
    dashboard_channel.rb          # ActionCable broadcasts
  views/
    dashboard/
      index.html.erb              # Main table
```

---

## Running the App

### CLI

```bash
dev-dashboard server start          # Start on default port (3939)
dev-dashboard server start -p 4000  # Start on port 4000
dev-dashboard server start -p 0     # Start on random free port (OS-assigned)
```

The script prints the actual URL on startup (important for `-p 0`).

### systemd (optional)

README includes instructions for setting up as a systemd user service (`~/.config/systemd/user/dev-dashboard.service`) for always-on operation.

---

## Configuration

Minimal. Stored in DB (projects table). No config files beyond standard Rails.

For the tmux socket: store the full `tmux_socket_path` per project (e.g. `/tmp/nix-flake-tmux/tmux-1000/default`). Users can find their socket path via `tmux display-message -p '#{socket_path}'`.

---

## Caching Strategy — Russian Doll Caching

**Learning goal:** Use Russian doll caching extensively to understand its pitfalls and tradeoffs in practice.

Russian doll caching nests fragment caches so that when an inner object changes, only its fragment (and its parents) are invalidated — siblings stay cached.

### Cache hierarchy

```
dashboard/project-#{project.id}-#{project.updated_at}
  └─ work_items/list-#{project.id}-#{project.updated_at}
       ├─ work_item/#{item.id}-#{item.updated_at}
       │    ├─ work_item/tmux_badge-#{item.id}-#{tmux_active}
       │    ├─ work_item/pr_badge-#{item.id}-#{item.gh_pr_state}
       │    └─ work_item/issue_badge-#{item.id}-#{item.gh_issue_state}
       ├─ work_item/#{item2.id}-#{item2.updated_at}
       │    └─ ...
       └─ ...
```

### Key rules

1. **`touch: true` on associations** — when a WorkItem updates, its parent Project must be touched so the outer cache busts. Without this, the list cache serves stale content.
2. **Cache keys include `updated_at`** — ActiveRecord's `cache_key_with_version` handles this automatically. Use it.
3. **Volatile data (tmux status) needs special handling** — tmux session state changes outside the DB. Options:
   - Short TTL on the tmux badge fragment (e.g. `expires_in: 30.seconds`)
   - OR: exclude tmux badge from caching and always render live
   - OR: touch the WorkItem when tmux state changes (via hook)
4. **Collection caching** — use `render partial: ..., collection: ..., cached: true` for the work items list to let Rails batch-read cache keys.
5. **ViewComponent caching** — components can participate via `#cache_key` method. The drawer/form don't need caching (rarely rendered), but work item components do.

### Known pitfalls to watch for

- **Stale outer cache** — forgetting `touch: true` or `touch` not propagating through the full chain
- **Cache key explosions** — including too many volatile attributes in the key (e.g. `Time.current`) defeats the purpose
- **Development confusion** — caching is off by default in dev (`config.action_controller.perform_caching = false`). Must run `rails dev:cache` to test. Already enabled for this project.
- **Counter-intuitive invalidation** — reordering work items (changing `priority_position`) must touch the item so the list re-renders in the new order
- **N+1 on cache miss** — when the outer cache busts, all inner fragments re-render. Ensure eager loading is in place for the cold-cache path.

### Where NOT to cache

- Settings drawer (infrequent, user expects fresh data)
- Webhook/hook endpoints (write-only, no rendering)

---

## Non-goals for v1

- Authentication
- Multi-user
- Mobile-optimized UI
- Notifications / alerts
- GitHub webhooks (polling + shim is sufficient)
- Deployment to a server (local only)
