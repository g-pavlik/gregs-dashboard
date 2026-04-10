# Hook Installation Status

Current hook installations for Greg's local dev environment.

## Tmux Hooks

**Location:** `~/.tmux.conf` (symlinked from `~/dotfiles/.tmux.conf`)

```
set-hook -ga session-created 'run-shell "/work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN"'
set-hook -ga session-closed  'run-shell "/work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN"'
```

- Uses `-ga` (global append) to chain with the existing `tmux-session-recorder` hooks
- Persists across tmux restarts via `~/.tmux.conf`
- Token: `gd_07591a...` (local-dev)

## Git Hooks

**Location:** `/fh/core/.git/hooks/post-checkout`

```sh
#!/bin/sh
GIT_DIR=.git /work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN
```

- Shared across all worktrees (git hooks in main repo apply to worktrees)
- `GIT_DIR=.git` is required — `git worktree add` doesn't set it
- Triggers on: `git checkout`, `git switch`, `git worktree add`

## What's Not Hooked (Yet)

- **GitHub webhooks** — needs public deployment first
- **git branch delete / worktree remove** — no native git hook for these
