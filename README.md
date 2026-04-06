# Dev Dashboard

A single-user Rails app that aggregates tmux sessions, git branches, GitHub issues, and GitHub PRs into a unified dashboard. Runs locally, no auth.

**Stack:** Rails 8.x, SQLite, Solid Queue, Solid Cache, Tailwind CSS, Turbo Streams, StimulusReflex

## Setup

Requires [Nix](https://nixos.org/) with flakes enabled.

```bash
nix develop .
bin/rails db:setup
bin/dev
```

## Tests

```bash
bin/rails test                                              # unit tests
nix develop . --command bash -c 'bin/rails test:system'     # system tests
nix develop . --command bash -c 'bundle exec cucumber'      # cucumber features
```
