# gd-agent Installation Guide

`gd-agent` pushes local tmux and git state to your Greg's Dashboard instance.
It auto-detects the context (tmux or git) and sends the right data.

## Prerequisites

- `curl` (for HTTP requests)
- `git` (for branch/worktree detection)
- `tmux` (for session detection)

## 1. Create an API Token

Open the dashboard, click the settings gear, scroll to **API Tokens**.
Enter a label (e.g. "laptop") and click **Create Token**.

Copy the token immediately — you won't see it again.

## 2. Install Tmux Hooks

Add to your `~/.tmux.conf`:

```tmux
# Push session state to dashboard
set-hook -ga session-created 'run-shell "/path/to/gd-agent https://YOUR-DASHBOARD/h/YOUR-TOKEN"'
set-hook -ga session-closed  'run-shell "/path/to/gd-agent https://YOUR-DASHBOARD/h/YOUR-TOKEN"'
```

**Notes:**
- Use `-ga` (append) if you have existing session hooks. Use `-g` if not.
- Replace `/path/to/gd-agent` with the actual path to the script.
- Apply immediately without restarting tmux: `tmux source-file ~/.tmux.conf`

## 3. Install Git Hooks

Create `.git/hooks/post-checkout` in your project's **main repo** (not a worktree):

```sh
#!/bin/sh
GIT_DIR=.git /path/to/gd-agent https://YOUR-DASHBOARD/h/YOUR-TOKEN
```

Then make it executable:

```sh
chmod +x .git/hooks/post-checkout
```

**Notes:**
- `GIT_DIR=.git` is required — `git worktree add` runs the hook without setting it.
- This hook is shared across all worktrees automatically.
- Triggers on: `git checkout`, `git switch`, `git worktree add`.

## 4. Set Sync Mode (Optional)

If running locally with push hooks installed, switch to push mode to
disable redundant polling for tmux and git:

```sh
GD_SYNC_MODE=push bin/dev
```

GitHub API polling remains active (webhooks need a public URL).

## How It Works

The script detects its context from environment variables:

| Variable | Context | What gets sent |
|----------|---------|----------------|
| `GIT_DIR` | Git hook | Repo path, current branch, all worktrees |
| `TMUX` | Tmux hook | Socket path, all sessions with branches |

If both are set (git hook inside tmux), `GIT_DIR` takes priority.

The script always exits 0 and has a 5-second timeout — it never blocks
your workflow. Errors go to stderr for debugging.

## Troubleshooting

**Hook not firing?**
- Check: `tmux show-hooks -g | grep session` (tmux)
- Check: `ls -la .git/hooks/post-checkout` (git, must be executable)
- Check: `cat .git/hooks/post-checkout` (verify content)

**Request not reaching server?**
- Test manually: `GIT_DIR=.git /path/to/gd-agent https://host/h/TOKEN`
- Check server logs: `tail -f log/development.log | grep HooksController`

**Token rejected (401)?**
- Verify token in dashboard settings (check prefix matches)
- Tokens are case-sensitive — copy exactly

**Project not found (404)?**
- The project path in the dashboard must match the repo root path exactly
- For tmux: the project's `tmux_socket_path` must match, or a session's
  working directory must match the project path
