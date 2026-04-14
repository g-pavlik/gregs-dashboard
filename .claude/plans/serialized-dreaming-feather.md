# Fix: Merged PR archiving edge case + tmux session guard

## Context

When there's no GH issue, the flow is: branch → PR → PR merged → done. The done state UI (dimmed row, archive button, merged icon) already works for merged PRs. Two gaps remain:

1. `archive_stale_items` line 31 (`next if item.branch_name.present?`) blocks auto-archiving unranked items with merged PRs when branch_name persists — line 28 already protects items with active worktrees, so line 31 is redundant
2. If a tmux session is still open for a done item, the archive button should be hidden — the item stays dimmed but can't be archived until the session is closed

## Changes

### 1. `app/jobs/sync_all_job.rb` — remove redundant branch guard

Remove `next if item.branch_name.present?` (line 31). Line 28 (`next if item.branch_name.present? && item.worktree_path.present?`) already protects active branches.

### 2. `app/views/dashboard/_work_item_row.html.erb` — tmux guard on archive button

Change the done+archive button condition from `if done` to `if done && !tmux_sessions[item.id]`. When done but tmux is active, fall through to the normal drag/promote/demote buttons (no archive offered).

### 3. Tests

#### `test/jobs/sync_all_job_test.rb` — add two tests

- **"archives unranked item with merged PR and branch_name"**: Create item with `branch_name`, `gh_pr_state: "merged"`, no issue, no priority_position → assert `archived: true` after job runs
- **"does not archive ranked item with merged PR"**: Same but with `priority_position: 1` → assert `archived: false`

#### `test/controllers/dashboard_controller_test.rb` — add two tests

- **"done item without tmux shows archive button"**: Create item with `gh_pr_state: "merged"`, `priority_position: 1` → assert archive button `✓` present
- **"done item with tmux session hides archive button"**: Same item but stub tmux_sessions to include its id → assert no archive button, assert tmux dot still visible

## Files

| File | Change |
|---|---|
| `app/jobs/sync_all_job.rb` | Remove line 31 |
| `app/views/dashboard/_work_item_row.html.erb` | Guard archive button on `!tmux_sessions[item.id]` |
| `test/jobs/sync_all_job_test.rb` | 2 new tests for archive behavior |
| `test/controllers/dashboard_controller_test.rb` | 2 new tests for tmux guard on archive button |

## Verification

- `bin/rails test` — all pass including new tests
