# Side Notes — Future Changes

- **Remove 10-item limits**: Branch/worktree/GH sync currently capped at 10 each. Remove once polling is async via Solid Queue.
- **Switch to perform_later**: `SyncAllJob.perform_now` in the controller should become `perform_later` with Solid Queue periodic scheduling.
- **Add sync debouncing**: Cache sync timestamp on the project, skip sync if less than 1 minute ago to avoid re-syncing on every page load.
