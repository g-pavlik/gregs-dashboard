# Dev Dashboard — Claude Code Instructions

## Running Tests

- **Unit tests:** `bin/rails test`
- **System/Cucumber tests:** `nix develop . --command bash -c 'bin/rails test:system'` or `nix develop . --command bash -c 'bundle exec cucumber'`
- Never run `playwright install` — Playwright is provided by the Nix devshell. The flake pins `playwright-driver` to match `playwright-ruby-client`.

## After Code Changes

Always run `touch tmp/restart.txt` after modifying Ruby files. Puma uses `plugin :tmp_restart` and the async queue adapter runs jobs in Puma threads — stale class references persist until restart.

## Styling

All colors must use semantic design tokens defined in `app/assets/tailwind/application.css` via Tailwind v4 `@theme`. Never use raw Tailwind color classes (e.g. `text-green-400`). When a new color is needed, check existing tokens first; if nothing fits, ask before adding a new one.

## RTK (Rust Token Killer)

RTK hooks rewrite shell commands automatically. For Playwright CLI commands, use `rtk proxy playwright ...` to bypass the hook.

## Architecture Overview

- Rails 8.x, SQLite, Solid Queue, Solid Cache
- Async queue adapter in development (jobs run in Puma threads, no separate worker)
- Account model (single-user for now, multi-user later), no web auth yet
- API tokens for push-based hook authentication (SHA256 digest, shown once)
- Turbo Streams for real-time updates (broadcast_refresh_to)
- `GD_SYNC_MODE=push` disables git/tmux polling, relies on `gd-agent` hooks

## Data Model

- **Project** has many **WorkItems**, has many **WorkItemBranches** (denormalized project_id)
- **WorkItem** has many **WorkItemBranches** (branches). Issues live on WorkItem (`gh_issue_number`, `gh_issue_state`)
- **WorkItemBranch** holds branch name, worktree path, and all PR fields. Same branch can appear on multiple work items (unique on `work_item_id + branch_name`)

### Display Rules

- `WorkItemBranch.for_display`: returns all open-PR branches, or the most-recently-updated merged-PR branch if none are open
- `WorkItem.display_pr_state`: "open" if any branch has open PR, "merged" if any merged, else first state

### Branch Sync Logic

- Each branch gets its own work item (1:1). Worktree path is a transient marker.
- Switching a worktree clears the old branch's worktree_path and updates the new one
- Tmux session state persisted on `work_item_branches.tmux_session` (not in-memory)
- `importance_score` persisted on `work_items` column, refreshed after sync jobs

## Background Jobs

- **SyncAllJob** — full sync triggered on page load (debounced 30s). Runs BranchSync, GithubSync, TmuxSync, then promotes/archives/links stacks
- **TmuxPollJob** — self-rescheduling every 5s, broadcasts Turbo refresh only when sessions change. Dedup guard: 1-minute cache key prevents multiple chains
- **WorkItemSyncJob** — per-item sync, iterates all branches. Interval scales with priority position

## Push Hooks (`bin/gd-agent`)

- Single script, auto-detects tmux vs git from env vars (`GIT_DIR` checked before `TMUX`)
- Single URL param: `https://host/h/TOKEN`
- Server endpoint: `POST /h/:token` → `HooksController#receive`
- See `INSTALL.md` for setup, `HOOKS.md` for current installation status

### Known gotchas
- `git worktree add` runs post-checkout WITHOUT setting `GIT_DIR` — hook needs `GIT_DIR=.git` prefix
- `git rev-parse --show-toplevel` returns worktree dir, not main repo — use `--git-common-dir`
- tmux `set-hook -g` overwrites — use `-ga` to append alongside existing hooks
- `data-turbo-permanent` on interactive elements (drawer, pagination) to survive broadcast morphs

## Testing Helpers

`WorkItemTestHelper` (in `test/test_helper.rb`) provides:
- `create_work_item_with_branch(project:, branch_name:, **attrs)` — creates a work item with an associated branch
- `find_branch(work_item, branch_name)` — finds a branch by name on a work item
