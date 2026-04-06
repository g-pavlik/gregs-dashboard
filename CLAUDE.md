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
- Single-user, no auth, runs locally
- Turbo Streams for real-time updates (broadcast_refresh_to)

## Data Model

- **Project** has many **WorkItems**, has many **WorkItemBranches** (denormalized project_id)
- **WorkItem** has many **WorkItemBranches** (branches). Issues live on WorkItem (`gh_issue_number`, `gh_issue_state`)
- **WorkItemBranch** holds branch name, worktree path, and all PR fields. Same branch can appear on multiple work items (unique on `work_item_id + branch_name`)

### Display Rules

- `WorkItemBranch.for_display`: returns all open-PR branches, or the most-recently-updated merged-PR branch if none are open
- `WorkItem.display_pr_state`: "open" if any branch has open PR, "merged" if any merged, else first state

### Branch Sync Logic

- Worktree-first lookup: if a branch's worktree path matches an existing work item's branch, attach to that work item
- Otherwise find by branch name, or create a new work item
- Branches are shared: switching a worktree to an existing branch attaches it to the work item without removing from others

## Background Jobs

- **SyncAllJob** — full sync triggered on page load (debounced 30s). Runs BranchSync, GithubSync, TmuxSync, then promotes/archives/links stacks
- **TmuxPollJob** — self-rescheduling every 5s, broadcasts Turbo refresh only when sessions change. Dedup guard: 1-minute cache key prevents multiple chains
- **WorkItemSyncJob** — per-item sync, iterates all branches. Interval scales with priority position

## Testing Helpers

`WorkItemTestHelper` (in `test/test_helper.rb`) provides:
- `create_work_item_with_branch(project:, branch_name:, **attrs)` — creates a work item with an associated branch
- `find_branch(work_item, branch_name)` — finds a branch by name on a work item
