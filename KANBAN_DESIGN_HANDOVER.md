# Handover: Epic Kanban / Focus Board — design pass

Context document for a design session. Everything under "Agreed scope" is decided;
your job is the open design questions at the bottom. No backend work here — the
data model is settled, you're designing the view.

## The app

Personal single-user dev dashboard (Rails 8.1, SQLite, Hotwire). Tracks projects →
work items → branches/worktrees/PRs/issues/tmux sessions across repos. Current main
view: two tables on one dashboard page — "prioritized" (manually ranked, drag-sort)
and "unprioritized" (auto-ranked by importance score). Live updates via Turbo
Stream `broadcast_refresh_to` with morphing.

### Existing UI inventory (dashboard row)

- Title with inline-edit (click to edit, Stimulus)
- Branch name(s), PR link, issue link, status badge with octicon
  (merged/closed/stale/pr_open/new/branch/bare)
- Tmux session indicator dot (`--color-indicator-active`)
- Drag handle + move up/down/promote/demote buttons (Stimulus `sortable` controller,
  server-persisted positions)
- Status filter `<select>` in the table header (customizable base-select, styled)
- Rows: `data-status`, `data-title`, `data-testid='work-item-row'`

### Hard constraints

- **Tailwind v4 with semantic tokens only** — all colors via `@theme` tokens in
  `app/assets/tailwind/application.css` (light + dark variants exist). Raw Tailwind
  color classes (`bg-green-400`) are forbidden. If a token is missing, propose it,
  don't invent hexes inline. Current tokens: surface-primary, surface-header,
  border-subtle, border-muted, text-primary/secondary/muted/heading,
  state-open/merged/closed/progress/alert/neutral/blocked/dev,
  surface-alert/dev, indicator-active.
- Hotwire only: Turbo + Stimulus via importmap, no React/build step.
- Page is refreshed by broadcast morphs every sync — interactive elements that hold
  state (open drawers, in-progress drags, textareas) need `data-turbo-permanent`
  (with unique ids) or a morph guard, or user state gets eaten mid-interaction.
- Reuse the existing `sortable` Stimulus controller pattern for drag/drop if possible.
- Desktop-first; it lives on a monitor, mobile is best-effort.

## Agreed scope (epics feature, already decided — do not redesign)

Data model:

- Epic = a WorkItem with `epic: true`. Keeps branch/worktree/tmux/issue/status for free.
- `work_items.epic_id` (nullable self-FK) = membership. An epic holds a *forest* of
  work items: independent items, whole PR-stacks, mixed roots.
- Membership resolution walks ancestry: stack root's epic covers the whole stack.
  `epic_id` nil = standalone item ("its own implicit epic").
- No epics inside epics.
- `work_item_branches.forked_from` = origin branch, shown as a "⑂ from epic-foo" marker.
- `work_items.notes` = plain text column, plain textarea, `simple_format` display.
  No rich text editor.

Branch/worktree naming: epic branch `epic-foo`, member branches `epic-foo--bar`,
flat sibling worktree dirs named after branches.

GitHub: epic ↔ GH issue via existing `gh_issue_number`; members ↔ native GH
sub-issues. Dashboard reads, never writes GH.

Session orchestration (buttons exist per row, designed separately but cards should
surface them): create worktree, start tsf (tmuxinator), start Claude fresh /
continue (`claude` / `claude -c`) in a tmux window named `claude`, and a read-only
"peek" — `tmux capture-pane` snapshot polled into a `<pre>`.

## The board — requirements

A fixed-shape focus board. **Not** a generic kanban with arbitrary columns:

- **1 "main" slot** — the one thing Greg is supposed to be doing.
- **Up to 5 "side-quest" slots** — second-priority epics.
- State is one column: `work_items.focus_slot` (0 = main, 1–5 = side, nil = off-board).
- Drop targets accept an epic **or** a bare work item (dropping a bare item
  auto-promotes it to an epic).
- Dropping onto the occupied main slot **swaps** the two cards.
- Cards are condensed epic summaries. Proposed contents (challenge/refine freely):
  epic title, member rollup (n open / n merged / n stale), tmux/claude activity
  indicators, first line of notes, quick actions (tsf / claude / peek).

Motivation: Greg keeps losing track of things. The board answers "what am I doing
and what's on deck" at a glance; the tables below answer "what exists".

## Open design questions (your job)

1. **Placement**: strip above the existing tables on the one dashboard page, vs a
   separate page/view. Prior lean: strip (one glance, no nav), separate page only
   if the board deserves a full screen. Decide and justify.
2. **Card layout**: visual hierarchy of the proposed contents; how much status
   rollup before a card gets noisy; where the quick actions live (always visible
   vs hover).
3. **Main vs side visual weight**: how dominant should the main slot be (size,
   position, color)?
4. **Empty states**: empty slot affordance ("drop an epic here"), empty board on
   first run.
5. **Drag sources**: drag rows from the tables onto slots? Drag cards between
   slots? Both? Keep the interaction consistent with the existing sortable rows.
6. **Peek integration**: where does the capture-pane snapshot render when triggered
   from a card (inline expand on the card, drawer, modal)?
7. **Off-board affordance**: removing a card from a slot (drag off? an × ?) —
   remember it must not archive/delete anything, just `focus_slot = nil`.

## Explicitly out of scope / backpocket (don't design for, don't block)

- "Incoming" approval area for auto-created items (later: `suggested_epic_id`)
- ttyd interactive in-browser terminal attach
- MCP server exposing dashboard context to Claude sessions
- Sub-epics, multi-user, mobile-first
