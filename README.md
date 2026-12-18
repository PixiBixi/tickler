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

## CLI

| Command | Does |
|---|---|
| `tickler add <title>` | Creates a reminder. `--at "YYYY-MM-DD HH:MM"` or `"YYYY-MM-DD"` (optional, earliest time; default now; a bare day means the working start, or now when that is already past and the reminder is not fixed or auto-run), `--fixed` (keeps exactly the `--at` time, never moved), `--duration <15m\|1h\|90m>` (default from `config`), `--deadline "YYYY-MM-DD[ HH:MM]"` (latest start; not with `--fixed`, not before the start), `--when <event>` (`merged`, `pipeline-green`, `pipeline-failed`, `approved`, `jira:done`, `jira:<status>`; without `--at`, the deadline is 3 working days from the working start), `--notes <text>` or `--notes -` (stdin), `--link <url>` (repeatable), `--session <uuid>`, `--cwd <dir>`, `--prompt <text>` (first message to Claude on resume), `--auto-run <read\|write>` (needs `--prompt` and a folder), `--fresh` (Resume starts a new session in the folder with the prompt; use it with a handoff file; needs `--prompt`), `--availability <busy\|free\|default>` (how its calendar event shows; `default` follows the app setting; not with `--every`), `--every <day\|weekday\|week\|<n>w\|month\|mon,thu>` (repeats it from `--at`, which it needs; with `--prompt` every occurrence starts a fresh session; not with `--when` or `--deadline`), `--until "YYYY-MM-DD"` or `--for <10d\|8w\|2mo>` (end of the series), `--json` |
| `tickler list` (alias `ls`) | Open reminders. `--due today` (default, overdue included), `week`, `overdue`, `all`; `--project <name>`; `--status done`; `--waiting`; `--json` |
| `tickler show <id>` | One reminder with notes, links and session. `--json` |
| `tickler done <id>` | Marks it done |
| `tickler snooze <id> --for 1h` | Pushes it back from now: `15m`, `1h`, `2d`. Or `--to "YYYY-MM-DD HH:MM"` |
| `tickler edit <id>` | `--title`, `--at` (also date-only), `--duration`, `--fixed` or `--no-fixed`, `--deadline` (`none` removes it; not on a fixed reminder, and not before the start), `--notes <text>` or `--notes -`, `--prompt <text>` (`""` removes it), `--when <event>` (`""` removes it), `--auto-run <read\|write\|off>`, `--fresh` or `--no-fresh`, `--availability <busy\|free\|default>` (not with `--series`) |
| `tickler edit <id> --series` | Changes a series and its future open occurrences not edited on their own: the `edit` flags but `--when` and `--deadline`, plus `--every`, `--until`, `--for`. A new rule or `--at` (the time of day; the series keeps its days) replaces those occurrences from the next match; `<id>` is the series or one of its reminders |
| `tickler series list` | Active series: rule, end, next occurrence. `--json` |
| `tickler series stop <id>` | Stops a series: future occurrences not edited on their own go, the rest stays |
| `tickler rm <id>` | Deletes it |
| `tickler plan [YYYY-MM-DD]` | Shows a day (default today): busy blocks without titles, reminders with times and durations, fixed ones marked, free gaps. `--json` items are `{start, end, kind, title}` with `kind` `busy`, `reminder` or `free`; a reminder also has `fixed` and `late` |
| `tickler slot` | Prints where a new reminder would go, creates nothing. `--duration <15m\|1h>`, `--day YYYY-MM-DD`, `--json` |
| `tickler config` | Shows the schedule settings. `config set <key> <value>`: `scheduling` (`auto`, `place-only`, `off`), `working-days` (`mon-fri`, `mon,wed,fri`), `working-hours` (`09:30-19:30`), `default-duration` (`15m`, at most the working day), `lunch` (`off`, `45m@12:00-14:00`) |
| `tickler resume <id>` | Focuses the tab of the reminder's Claude session in WezTerm, Ghostty or iTerm2, or reopens it with `claude --resume` in the reminder's folder. A session of the Claude desktop app opens in the app instead, through its `claude://code/continue` link, which carries no prompt. A resume prompt is sent as the first message of a reopened session, and typed without Return into a running one (WezTerm, iTerm2). A `--fresh` reminder skips all of this and starts a new session in its folder with `claude -- <prompt>`; when it was created in the Claude desktop app, the new session opens there instead (`claude://code/new`), with the prompt in its input waiting for Return, and a terminal takes over if the app cannot open. `TICKLER_TERMINAL=wezterm\|ghostty\|iterm` picks where new tabs open |
| `tickler status <id>` | Live state of the linked GitLab MRs, Jira issues and GitHub PRs (pipeline, approvals, ticket status, checks). `--json` |
| `tickler completion zsh` | Prints the shell completion script (also `bash`, `fish`): subcommands, options, and reminder ids with their title |
| `tickler skill install` / `status` | Installs the Claude Code skill of this version in `~/.claude/skills/tickler` (`$CLAUDE_CONFIG_DIR` honored); an edited skill is only replaced with `--force` |
| `tickler hook install` / `status` / `uninstall` | Adds, checks or removes the SessionStart hook in `~/.claude/settings.json` (`$CLAUDE_CONFIG_DIR` honored); only Tickler's own entry is touched |
| `tickler hook session-start` | Run by Claude Code, not by hand: reads the hook JSON on stdin, prints the digest of the session's repository (for Claude) and a summary line (for the terminal), or nothing; always exits 0 |
| `tickler version` | Prints the version (also `--version`) |
| `tickler import-apple --list Claude` | One-shot import of the open reminders of an Apple Reminders list, which is left untouched |

- Completion: add `source <(tickler completion zsh)` to `~/.zshrc`; `tickler rm <Tab>` then lists open reminders as `id -- date title`.
- `--session` defaults to `CLAUDE_CODE_SESSION_ID`, and `--cwd` to the current directory when a session is known (a relative or `~` path is stored absolute).
- `--when` refuses a link Tickler cannot query (a Jira key not in capitals, a partial MR path) and a GitLab host `glab` has no login for: the reminder would otherwise wait until its deadline. `edit --notes` on a waiting reminder makes the same check on the links the new notes leave; pass `--when ""` with it to drop the trigger.
- Links come from the notes and from `--link`: `edit --notes` replaces the notes' links and keeps every `--link` one, even one the old notes also contained. Links saved by Tickler 0.14 or earlier count as `--link` ones.
- `edit` applies all its flags at once or none: a refused flag leaves the reminder untouched.
- Dates on the CLI take only the strict local formats `YYYY-MM-DD HH:MM` and `YYYY-MM-DD`.
- In a terminal, `list` prints a table grouped by Overdue, Today, Tomorrow, Later, and each id is a link that opens the reminder in the app (⌘-click in WezTerm, Ghostty or iTerm2). Piped, or with `NO_COLOR`, it prints one plain line per reminder.
- Exit codes: `0` ok, `1` runtime error, `2` usage error, `3` unknown id.
- `TICKLER_DB=<path>` (or the hidden `--db <path>`) points everything at another database.

### JSON

`list --json`, `status --json` and `plan --json` print an array, the other commands one object. A reminder looks like this:

```json
{
  "id": "r8wh83",
  "title": "OPS-2204: check le dashboard CTO",
  "notes": "Epic https://acme.atlassian.net/browse/OPS-2204",
  "due": "2026-10-01 11:00",
  "notBefore": "2026-10-01 09:30",
  "deadline": null,
  "durationMinutes": 15,
  "fixed": false,
  "late": false,
  "dueISO": "2026-10-01T11:00:00+02:00",
  "firedAt": null,
  "firedReason": null,
  "originalDue": "2026-10-01 11:00",
  "rescheduleCount": 0,
  "status": "open",
  "source": "claude",
  "sessionId": "5b26f281-1806-47aa-8842-0e264f7b9d35",
  "cwd": "/Users/you/src/platform-services",
  "resumePrompt": null,
  "project": "platform-services",
  "overdue": false,
  "trigger": null,
  "waiting": false,
  "autoRun": null,
  "fresh": false,
  "lastRun": null,
  "links": [{ "kind": "jira", "label": "OPS-2204", "url": "https://acme.atlassian.net/browse/OPS-2204" }]
}
```

`due` is the planned time of a flexible reminder and the exact time of a fixed one; `notBefore` is the earliest time asked, `deadline` the latest start or null, `late` is true when no slot fits before the deadline. `trigger` is the awaited event; once it fires, `firedReason` says why (`MR !412 merged`) and the reminder is due at `firedAt`. `autoRun` is `read`, `write` or null; with a `trigger`, the run starts only once the event fires, and a deadline passed with the event still pending notifies like a plain reminder; `fresh` is true when Resume, and an auto-run, start a new session in `cwd` instead of continuing `sessionId`; `lastRun` is null or `{state, verdict, headline, figures, nextStep, denials, startedAt, endedAt}`. Runs happen in Tickler.app only, never from the CLI; at most two start on their own at a time, the others wait for one to end (Run now is not held back). `read` runs only what your Claude Code allow rules already permit (`dontAsk`), so a broad allowlist widens it.

Link kinds: `gitlabMR`, `jira`, `grafana`, `slack`, `githubPR`, `other`.

## App

| Where | What |
|---|---|
| Menu bar | Count of today's reminders (overdue included); the glyph turns solid while one is overdue. The popover shows the next reminder with Resume, Snooze and Done, then overdue, today, tomorrow and later |
| Window | Views (Today, Next 7 Days, Overdue, All, Done), projects from the session folder, a Waiting group, a 7-day strip to filter on a day, search, and a detail pane where title, date, notes and resume prompt edit in place |
| Series | A repeating reminder keeps 5 weeks of occurrences ahead (at least two), created by the CLI and the app. An open one closes as Skipped (shown in Done) once a later one comes due after its time, so a snoozed one lives until the next occurrence after its new time; one whose background run is still going stays open. The detail pane shows the rule with **Stop Repeating** |
| Notifications | One per reminder at its time, with Resume Session, Snooze 15 min, Snooze 1 hour, Tomorrow 09:30, Reschedule (type "thursday 2pm" or "in 3h"), Open Ticket, Open Slack Thread or Open Link, Mark Done. Reminders missed while the Mac slept are notified on wake, as one summary beyond three |
| Live status | For each linked GitLab MR, Jira issue or GitHub PR: pipeline, approvals, threads, conflicts, ticket status and assignee, checks. **Approve…** appears when GitLab says you may approve, and asks for confirmation first. Data from `glab`, `jira` and `gh`, refreshed when older than 2 minutes. GitLab links are only queried on hosts listed in glab's `config.yml` (plus `gitlab.com` and `GITLAB_HOST`), so a link to an unknown host never receives a token. A `GITLAB_TOKEN` from the environment or the login shell only goes to `GITLAB_HOST` (`gitlab.com` when unset): other hosts use glab's own login. A Jira link is only queried on the server jira-cli is set up for (`JIRA_SERVER`, else `server` in its config file); when neither can be read, every Jira link is queried. The Jira API token goes in Settings > Live Status, kept in the keychain and passed to `jira` as `JIRA_API_TOKEN`; without it, `jira` falls back to its own config and your login shell |
| Triggers | Every 5 minutes while the app runs, reminders waiting for an event check their links; when it happens the reminder becomes due now and notifies with the reason. A link whose tool is off in Settings > Live Status, or on a GitLab host glab has no login for, is left out instead of holding the others; the detail pane names a tool that is off. **Stop Waiting** in the detail pane keeps the date and drops the event |
| Notch | When turned on in Settings, the next reminder due within 5 minutes (adjustable) shows in a pill under the notch, or under the menu bar on a screen without one, with a countdown and a `+N` badge for the others; "now" for 5 minutes after its time. Waiting reminders are left out until their event fires, and the pill stays off full screen apps. A click opens the reminder, the MR/PR logo opens the first MR or PR link, the terminal icon resumes the session; each hides the pill until the reminder is rescheduled |
| Calendar | Every open reminder from 7 days ago to 60 days ahead becomes an event of its duration (15 min by default), Free or Busy (the reminder's own choice, else the default from Settings), without alert, with a `tickler://open/<id>` link |

URLs: `tickler://open/<id>` opens a reminder, `tickler://view/today|week|overdue|all|done` opens the window on that view.

Keyboard: `⌥⌘N` new reminder from any app (Settings to change or turn it off), `⌘N` new reminder, `⌘R` resume the session, `⌘↩` mark done, `⌘O` open the window from the popover.

The date fields accept French and English: `demain 9h30`, `lundi 10h`, `dans 2h`, `tomorrow 3pm`, `monday 10am`, `in 45 minutes`, `2026-10-06 10:00`.

### Settings

| Tab | Setting | Default |
|---|---|---|
| General | Language | System, or force English or French (after a relaunch) |
| General | Appearance | System, or force Light or Dark (applies at once) |
| General | Open at login | Off |
| General | New reminder from anywhere | On, `⌥⌘N`: click the shortcut to record another one (needs `⌘`, `⌥` or `⌃`) |
| General | Show the next reminder near the notch | Off; 5 minutes before when on (1 to 120) |
| Schedule | Scheduling mode (automatic, place only, off), working days, working hours, default duration, lunch, busy calendars | Automatic, Mon-Fri, 09:30-19:30, 15 min, no lunch, none chosen. Flexible reminders are placed in free time outside the chosen calendars' events |
| Calendar | Copy reminders to | None. Pick a writable calendar, for instance a "Claude" calendar created in Google Calendar with its default notifications set to none |
| Calendar | Events show as | Free. Busy blocks the time for whoever sees the calendar; a reminder can override it in its details or with `--availability`. Also asked during onboarding |
| Sessions | Terminal | Automatic: a running session is found in WezTerm, Ghostty or iTerm2; new tabs open in the first one running. Or pick one of those installed, which then always gets the new tabs. Ghostty 1.3 cannot tell which tab holds a session: Tickler brings Ghostty forward instead of the exact tab |
| Sessions | WezTerm binary | Found automatically in `/opt/homebrew/bin`, `/usr/local/bin`, then the app bundle |
| Live Status | `glab`, `jira`, `gh`, Jira API token | All tools on, no token |
| Claude Code | Skill, Session Start Hook | Installs or updates them (same as `tickler skill install`, `tickler hook install`) |

For notifications to stay on screen until you act, set Tickler's alert style to **Persistent** in System Settings, Notifications.

### Troubleshooting

| Symptom | Fix |
|---|---|
| After each upgrade, "Tickler wants to access key Tickler: Jira API token in your keychain" | Enter your password and click **Always Allow**, once per version. Without an Apple Developer account, macOS ties the keychain entry to the exact build, not to the signing certificate |
| Calendar, notifications or terminal access asked again after switching from a source build to the cask | Expected once: the two builds are signed with different certificates. Grant it again; later `brew upgrade`s keep it |
| A Jira card shows `jira: ...` instead of the ticket | Save the Jira API token in Settings > Live Status, or check `jira me` in a terminal |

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
