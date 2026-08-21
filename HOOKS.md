# Hook Installation Status

Current hook installations for Greg's local environment. All hooks target the
local production instance (`systemd --user` service `gd-dashboard`, puma on
`localhost:3000`) — the Fly deployment was destroyed 2026-08-20.

## Tmux Hooks

**Location:** `~/.tmux.conf` (symlink to `~/dotfiles/dot-tmux.conf` — edit the dotfiles file)

```
set-hook -ga session-created 'run-shell "/work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN"'
set-hook -ga session-closed  'run-shell "/work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN"'
```

- Uses `-ga` (global append) to chain with the existing `tmux-session-recorder` hooks
- Persists across tmux restarts via the config; for a running server the hooks
  must also be rewritten in place (`set-hook -g` recorder, then `-ga` gd-agent)
- Token: `gd_06d7f1...` (originally issued by the Fly instance; its digest came
  over with the imported DB)

## Git Hooks

**Locations:**
- `/fh/core/.git/hooks/post-checkout`
- `/work/gregs-project-dashboard/.git/hooks/post-checkout`

```sh
#!/bin/sh
GIT_DIR=.git /work/gregs-project-dashboard/bin/gd-agent http://localhost:3000/h/TOKEN
```

- Shared across all worktrees (git hooks in main repo apply to worktrees)
- `GIT_DIR=.git` is required — `git worktree add` doesn't set it
- Triggers on: `git checkout`, `git switch`, `git worktree add`
- Same `gd_06d7f1...` token as tmux

## What's Not Hooked (Yet)

- **GitHub webhooks** — needs public deployment first
- **git branch delete / worktree remove** — no native git hook for these
