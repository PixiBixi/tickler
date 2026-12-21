<p align="center">
  <img src="assets/brand/tickler-app-icon.svg" width="128" alt="Tickler icon">
</p>

<h1 align="center">Tickler</h1>

<p align="center">Reminders that Claude Code writes for you, with a macOS menu bar app that notifies you on time and brings the Claude session back in one click.</p>

Website: [tickler.jdelgado.fr](https://tickler.jdelgado.fr)

![Tickler: a reminder with the live status of its merge request and Jira issue](assets/screenshots/live-status.png)

- **The Claude Code skill** ([`skills/tickler`](skills/tickler/SKILL.md)): teaches Claude when and how to create reminders, with the session, the links and the prompt to resume with, and to offer follow-ups on its own (chase a review two days after opening an MR, re-measure 24 h after a rollout).
- `tickler`: the CLI Claude uses to add, list and close reminders (JSON output).
- `Tickler.app`: menu bar item with a badge, a window filtered by date, notifications with actions (resume the session, snooze, reschedule, done, open the ticket or Slack thread), live status of the linked MRs, tickets and PRs with an Approve button, and a one-way copy of every reminder into a calendar of your choice.

Both share one SQLite file: `~/Library/Application Support/Tickler/tickler.sqlite`. The CLI works while the app is closed; the app picks up its changes instantly.

Requirements: macOS 14 or later; to build from source, Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen). Optional: [WezTerm](https://wezterm.org), [Ghostty](https://ghostty.org) or [iTerm2](https://iterm2.com) for session resume; `glab`, `jira` ([jira-cli](https://github.com/ankitpokhrel/jira-cli)) and `gh`, logged in, for live status.

| Resume with a prompt | New reminder | Reschedule |
|---|---|---|
| ![Resume button that sends a prompt to Claude](assets/screenshots/resume-prompt.png) | ![New reminder sheet with a natural language date](assets/screenshots/new-reminder.png) | ![Reschedule popover with quick picks and a calendar](assets/screenshots/reschedule.png) |

## Install

```bash
brew install --cask pixibixi/tap/tickler
# Installs /Applications/Tickler.app and the tickler CLI, then open Tickler once to set it up
```

The release is signed with a self-signed certificate, not notarized: the cask removes the quarantine flag so macOS opens it. Permissions granted to Tickler survive upgrades, as every release uses the same certificate.

From source:

```bash
brew install xcodegen
make install
# Installs ~/.local/bin/tickler and ~/Applications/Tickler.app
open ~/Applications/Tickler.app
```

The app is ad-hoc signed by default, so macOS asks for the calendar and automation permissions again after every rebuild. To keep them, create a local signing identity once (it asks for your password to trust the certificate); `make` then uses it automatically:

```bash
scripts/create-local-signing-identity.sh
```

Or, with an Apple Development certificate (Xcode, Settings, Accounts, your Apple ID, Manage Certificates), sign with your team:

```bash
make install DEVELOPMENT_TEAM=XXXXXXXXXX
```

## Claude Code skill

The skill is what makes Claude use Tickler: "remind me to merge this tomorrow at 10am" becomes a reminder tied to the current session, with the MR link and the prompt to resume with.

```bash
tickler skill install
# installed  ~/.claude/skills/tickler/SKILL.md (Claude Code picks it up in the next session)
```

The setup assistant and Settings offer the same button. The skill ships with each version: run it again after an upgrade, `tickler skill status` tells whether the installed one is current.

| Ask Claude | It runs |
|---|---|
| "remind me to merge this tomorrow 10am" | `tickler add` with the session, folder, MR link and a resume prompt |
| "check yesterday's reminders" | `tickler list --due today --json`, then `tickler status` on linked MRs and tickets before acting |
| "push it to Monday" / "it's done" | `tickler edit --at` / `tickler done` |
| (after opening an MR or rolling out a change) | Offers a follow-up: `--when approved` once the MR is open (a dated chase when the project has no approval rule), a re-measure against the baseline after a rollout |

## Claude Code hook

When a session starts, Claude hears about the reminders of that repository (fired, overdue, due today, waiting) and lists them at the top of its first reply, each title a link that opens it in Tickler, plus a count of the overdue and due-within-the-hour ones elsewhere; it does nothing unless asked. The terminal shows one summary line, such as `Tickler: 1 overdue, 4 today in platform; 1 overdue elsewhere`.

```bash
tickler hook install
# installed  ~/.claude/settings.json (a SessionStart hook; new sessions and /clear only)
```

`tickler hook status` tells whether it is there, `tickler hook uninstall` removes it; the file's other content and key order are kept, and a symlinked settings file stays linked.

`tickler statusline` prints a segment for the Claude Code status line, such as `⏰ 2 (1 overdue)`; see [docs/cli.md](docs/cli.md#statusline) to add it to your own status line script.

## Claude Code plugin

In the Claude desktop app and VS Code, a row above the prompt shows the reminders due for the session's repository, such as `⏰ 2 (1 overdue)`, refreshed every minute. The terminal uses `tickler statusline` instead. Needs Claude Code 2.1.286 or later and the CLI in `/opt/homebrew/bin`, `/usr/local/bin` or `~/.local/bin`.

```bash
claude plugin install tickler --marketplace PixiBixi/tickler
```

At a terminal prompt: `/plugin install tickler --marketplace PixiBixi/tickler`. In the desktop app: + next to the prompt box, Plugins, Add marketplace `PixiBixi/tickler`, then Add plugin.

## CLI

| Command | Does |
|---|---|
| `tickler add <title>` | Creates a reminder (`--at`, `--when <event>`, `--link`, `--prompt`, `--every`) |
| `tickler list` | Open reminders (`--due today\|week\|overdue\|all`, `--json`) |
| `tickler show <id>` | One reminder with notes, links and session |
| `tickler done <id>` | Marks it done |
| `tickler snooze <id> --for 1h` | Pushes it back from now |
| `tickler edit <id>` | Changes a reminder, or a whole series with `--series` |
| `tickler resume <id>` | Focuses or reopens the reminder's Claude session |
| `tickler status <id>` | Live state of the linked MRs, tickets and PRs |
| `tickler upgrade` | Checks for a newer release and upgrades a Homebrew install (`--check` only checks) |

Full reference (every flag, JSON shape, notes): [docs/cli.md](docs/cli.md).

## App

- Menu bar count of today's reminders, with a popover for the next one.
- A window with views (Today, Next 7 Days, Overdue, All, Done), projects, search and in-place editing.
- Notifications with Resume, Snooze, Reschedule and Done actions.
- Live status of linked MRs, tickets and PRs, with an Approve button.
- Event triggers, a notch pill and a one-way calendar copy.

Features, settings and troubleshooting: [docs/app.md](docs/app.md).

## Development

| Command | Does |
|---|---|
| `make build` | Builds the package (core and CLI) |
| `make test` | Runs the Swift Testing suites |
| `make lint` | SwiftLint (strict) and SwiftFormat check |
| `make format` | Applies SwiftFormat |
| `make app` | Generates `Tickler.xcodeproj` with XcodeGen and builds the app |
| `make dev` | Incremental Debug build of the app, installed and relaunched (about 10 s) |
| `make install` / `make uninstall` | Installs or removes the CLI and the app (Release) |
| `scripts/bump.sh [--push]` | Cuts a release: next version from the commits ([cocogitto](https://github.com/cocogitto/cocogitto)), `CHANGELOG.md`, signed commit and tag; the pushed tag runs the release workflow |
| `make release VERSION=x.y.z SIGN_IDENTITY=<name>` | Universal signed zip in `dist/`, as the release workflow publishes on a `v*` tag |
| `scripts/create-release-signing-certificate.sh <owner/repo>` | Once: creates the release certificate and stores it as the repository's secrets |
| `cd site && npm ci && npm run dev` | The website ([Astro](https://astro.build)), deployed to GitHub Pages by the `site` workflow on changes under `site/` and on every `v*` tag |

`prek install` sets up the pre-commit (format, lint, gitleaks, markdownlint, actionlint) commit-msg (Conventional Commits) and pre-push (`swift test`, plus `make app` when the app or the core changed) hooks. Debug builds write PNGs of their windows when started with `TICKLER_SNAPSHOT=<dir>`.

Layout: `Sources/TicklerCore` (model, store, date parsing, planners, session resume, live status), `Sources/TicklerCLI`, `App/` (SwiftUI app), `project.yml` (XcodeGen), `assets/brand` (icon masters), `site/` (website). Design notes live in `docs/superpowers`.

## License

MIT
