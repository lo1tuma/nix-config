nix-config
========

This repository contains my darwin-specific nix configuration and dotfiles.

## Dependencies
* nix
* [nix-darwin](https://github.com/LnL7/nix-darwin)

## Install
* clone this repository to `$HOME/projects/nix-config`
* run `darwin-rebuild switch -I darwin-config=$HOME/projects/nix-config/config/default.nix`
* applying `com.apple.universalaccess` preferences requires Full Disk Access for the terminal running `darwin-rebuild`; if the write fails, activation warns and continues

## Local settings
* committed defaults live in `config/local-settings-default.nix`
* local overrides live in ignored `config/local-settings.nix`
* use local overrides for values like `git.userEmail`, `git.sshPublicKey`, `nix.hostPlatform`, `nix.nixpkgsSource`, `nix.autoOptimiseStore`, and `packages.nodejs`

## Agent dotfiles
* shared agent instructions live in `dotfiles/ai-agents/AGENTS.md`
* own skills live under `dotfiles/ai-agents/skills/`
* third-party skills are fetched per source repository at a pinned revision in `config/agent-dotfiles.nix`, never vendored; each one keeps its upstream licence beside it
* `darwin-rebuild switch` links managed files into `~/.codex` and `~/.claude`
* `darwin-rebuild switch` also installs `dotfiles/ai-agents/claude-managed-settings.json` as `/Library/Application Support/ClaudeCode/managed-settings.json`; Claude Code takes its default model and effort from there, so `/model` and `/effort` change only the running session and every launch starts from the defaults again
* `~/.claude/settings.json` is copied with the immutable flag set (`chflags uchg`), so Claude Code cannot save a `/model` or `/effort` choice into it; `/model <name>` still switches the running session, and `/effort` switches it through the slider with `s`
* activation also ensures Codex accepts both `AGENTS.md` and `agents.md` as project instruction filenames
* activation sets the Codex limit to 7 concurrent subagents per session
* the home directories stay real writable directories, so both tools can still create runtime state there

### Skill layers
* entry points are the skills invoked by hand, one per kind of work, and are named `flow-*` so typing `/flow` narrows to them
* entry points carry `disable-model-invocation: true` for Claude and `allow_implicit_invocation: false` for Codex, so they only run on an explicit `/flow-...`; the skills other entry points hand off to (`grill-me`, `flow-review-design`, `flow-code-design`, `flow-deep-dive`, `worktree-setup`) stay model-invocable and say in their description that they never start on their own
* lenses carry the judgment an entry point needs; they install to `~/.agent-skill-library/` instead of the scanned skill directories, so they cost no context until something reads one
* `~/.agent-skill-library/CATALOG.md` is generated from the same nix attribute set that pins the skills, so it cannot drift from what is installed
* keeping lenses out of the scanned directories holds the skill list inside Codex's 8000-character budget; with everything visible it was roughly 23000

### Which entry point for which work

| Work | Entry points, in order |
| --- | --- |
| Large feature, concept first | `concept`, then `deep-dive` per open topic, then `delivery-plan`, then the feature flow per milestone |
| Feature or milestone | `/plan`, `code-design`, `grill-me`, `implement-plan`, `address-review-comments` |
| Refactoring session | `plan-refactoring`, `grill-me` when the plan is large, then `refactor-next` per step |
| Reviewing a pull request | `review-design` |
| Deep security audit | `flow-security-audit` |

`grill-me`, `address-review-comments`, `simplify-codebase`, `worktree-setup`,
`worktree-run`, `handover` and `fix-renovate-prs` keep their own names and sit
alongside the `flow-*` entry points.

## tmux
* activation signs `tmux` with the `Nix Local Code Signing` identity from the login keychain. Add `/usr/local/libexec/tcc-stable/tmux/tmux` in System Settings → Privacy & Security → Developer Tools, then start a fresh tmux server to use it
* new panes and windows (`prefix + "`, `%`, `c`, `s`, `v`) open in the working directory of the pane they were created from
* `tmux-remux` saves sessions, windows, pane layouts and working directories using native tmux hooks, without an interval timer
* Zsh directory changes trigger a save too; new shells get the hook after a rebuild
* background saves and close captures keep the pane in its current mode; Remux records operational errors in `state.log` beside `state.db`
* `tm` or `tmux-attach-latest` restores the saved layout when no sessions exist, then attaches; reloading the configuration never restores closed sessions
* the pinned package adds `@remux_layout_only`: every pane returns as a fresh shell, including idle panes; program relaunch, scrollback and age filtering are disabled
* `prefix + Ctrl-s` saves, `prefix + Ctrl-r` browses snapshots, and `prefix + u` undoes the last pane/window closure
* snapshots live under `$XDG_DATA_HOME/tmux-remux` (default `~/.local/share/tmux-remux`); old Resurrect snapshots are left untouched

## USB-C power watchdog
* a root launchd daemon checks every 15 minutes for a USB-C port that sinks power from a charger without having received any USB Power Delivery source capabilities, which leaves the Mac on 5 V fallback power
* it sends that port controller a USB PD hard reset, which renegotiates the contract without a reboot; the battery bridges the brief power drop
* actions are logged to `/var/log/usb-c-power-watchdog.log`; `sudo usb-c-power-watchdog` runs the same check on demand

## Developer tools
* `/usr/local/bin/git` and `/usr/local/bin/python3` point to the Nix packages so default macOS PATH lookup avoids the Apple developer-tools shims

## Worktree cleanup
* `cleanup-worktrees` previews removal; `cleanup-worktrees --apply` removes eligible worktrees
* a launchd agent runs at login and hourly; missed calendar runs catch up after sleep
* scheduled cleanup requires 3 days without file or Git metadata changes in linked worktrees under `~/projects/.worktrees`
* manual runs default to 14 days; use `--days` to override the inactivity threshold
* branches must be ancestors of the last-fetched `origin/HEAD`, or the worktree's creation reflog must show only checkout initialization
* missing or expired creation reflogs do not qualify an unmerged worktree; squash merges that fail the ancestry check stay for manual review
* dirty, detached, locked, and open worktrees stay, as do worktrees containing ignored files outside known dependency and build directories
* local branches and Git history stay; `/clear` does not mark a worktree finished
* `git worktree lock <path>` protects a worktree until `git worktree unlock <path>`
* logs go to `~/Library/Logs/worktree-cleanup.log`

## npm cache
* the agent checks at login and hourly, and runs `npm cache verify` if the cache has gone seven days without verification
* logs go to `~/Library/Logs/npm-cache-verify.log`

## Alacritty
* launch Alacritty from `/Applications/Nix Apps/Alacritty.app`, never from a store path; store paths move on every bump and the Dock entry silently keeps the old one
* TCC binds Alacritty's folder grants to its ad-hoc code signature, which changes with every rebuild, so a stale grant denies Desktop, Documents and Downloads outright
* the `reset-alacritty-tcc-grants` agent runs `tccutil reset All org.alacritty` once per Alacritty store path change, so the next folder access prompts again instead of failing
* a launchd agent cannot edit `TCC.db` directly: that needs Full Disk Access, which cannot be granted to a binary whose path and signature change on every rebuild
