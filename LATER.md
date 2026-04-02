# Later — Deferred Features & Ideas

Items discussed during the initial spec conversation (2026-03-28) that were explicitly deferred.

## Stacked Branch Management (v2)

**Current (v1):** Stack detection via PR base branch ≠ main. Simple, works once PRs exist.

**v2 options:**
- `git merge-base` topology check for pre-PR stack detection
- Adopt Graphite (`gt`) for explicit stack metadata — most polished tool
- `git-town` — more workflow-oriented, stack-aware CLI
- `gh stack` — GitHub's own, newer, less mature

**Decision needed:** Whether to adopt an external tool or build topology detection in-house.

## Guided Shim Installation UI

A `/setup` page in the Rails app that:
- Detects if the `gh` shim is installed (`which gh` → is it our script or real binary?)
- Checks PATH ordering
- Detects if tmux hooks are configured
- Presents green/red status with copy-pasteable fix commands
- Similar UX to `rbenv doctor` or `gh auth status`

## Per-Project Daemon Architecture

Alternative to direct socket access for environments where the tmux socket isn't accessible from outside:
- Lightweight daemon boots inside `nix develop <project-path>`
- Exposes local HTTP endpoint for tmux queries
- Rails app talks to daemon instead of socket directly
- Lifecycle management TBD (systemd user units? supervised by the app?)

**Current status:** Not needed — socket at `/tmp/nix-flake-tmux/tmux-1000/default` is accessible from outside nix shell. Revisit if projects have truly isolated sockets.

## Multi-Repo UI

v1 has the Project entity and supports switching, but the UI is basic. Future ideas:
- Cross-project priority ordering
- Unified view across all projects
- Project-level health indicators (CI status, deploy state)

## AI Summary Section

The markdown export could include a Claude-generated paragraph on priorities:
- Pipe the dashboard markdown to Claude API
- Ask for priority summary / suggestions
- Append as `## AI Summary` section
- Could run on a schedule or on-demand

Requires Anthropic API key and adds latency/cost to the export.

## Claude Code Hooks Integration

- `PostToolUse` hook to auto-regenerate dashboard when Claude modifies files
- `Stop` hook to update dashboard when Claude finishes a task
- Feed dashboard state into Claude Code context automatically via CLAUDE.md or hooks

## Real-time Branch/Worktree Events

- `git post-checkout` hook → POST to dashboard
- `git worktree add` wrapper/hook
- File watcher on `.git/worktrees/` directory

## System Tests for Inline Edit Morph Guard

Branch `inline-edit-morph-guard` has system tests for the inline edit morph
guard fix. Tests are blocked by SQLite locking during Playwright runs — needs
investigation (dev server or Solid Queue holding the DB lock).

## Archive & History

- Track when work items were created, prioritized, completed
- Time-in-state analytics
- "What did I ship this week" report
