# CLI reference

`tickler` is the command line Claude uses to add, list and close reminders. It writes to the same SQLite file as the app and works while the app is closed. Back to the [README](../README.md); app features are in [app.md](app.md).

## Commands

| Command | Does |
|---|---|
| `tickler add <title>` | Creates a reminder ([flags](#add)) |
| `tickler list` (alias `ls`) | Open reminders: `--due today` (default, overdue included), `week`, `overdue`, `all`; `--project <name>`; `--status done`; `--waiting`; `--json` |
| `tickler show <id>` | One reminder with notes, links and session. `--json` |
| `tickler done <id>` | Marks it done |
| `tickler snooze <id> --for 1h` | Pushes it back from now: `15m`, `1h`, `2d`. Or `--to "YYYY-MM-DD HH:MM"` |
| `tickler edit <id>` | Edits a reminder ([flags](#edit)) |
| `tickler edit <id> --series` | Edits a series and its future occurrences ([flags](#edit---series)) |
| `tickler series list` | Active series: rule, end, next occurrence. `--json` |
| `tickler series stop <id>` | Stops a series: future occurrences not edited on their own go, the rest stays |
| `tickler rm <id>` | Deletes it |
| `tickler plan [YYYY-MM-DD]` | Shows a day (default today): busy blocks without titles, reminders with times and durations, fixed ones marked, free gaps. `--json` items are `{start, end, kind, title}` with `kind` `busy`, `reminder` or `free`; a reminder also has `fixed` and `late` |
| `tickler slot` | Prints where a new reminder would go, creates nothing. `--duration <15m\|1h>`, `--day YYYY-MM-DD`, `--json` |
| `tickler config` | Shows the schedule settings; `config set <key> <value>` ([keys](#config-keys)) |
| `tickler resume <id>` | Focuses or reopens the reminder's Claude session ([behaviour](#resume)) |
| `tickler status <id>` | Live state of the linked GitLab MRs, Jira issues and GitHub PRs (pipeline, approvals, ticket status, checks). `--json` |
| `tickler completion zsh` | Prints the shell completion script (also `bash`, `fish`): subcommands, options, and reminder ids with their title |
| `tickler skill install` / `status` | Installs the Claude Code skill of this version in `~/.claude/skills/tickler` (`$CLAUDE_CONFIG_DIR` honored); an edited skill is only replaced with `--force`; `--keep-edited` leaves it, prints `kept (edited, --force replaces it)` and exits 0 |
| `tickler hook install` / `status` / `uninstall` | Adds, checks or removes the SessionStart hook in `~/.claude/settings.json` (`$CLAUDE_CONFIG_DIR` honored); only Tickler's own entry is touched |
| `tickler hook session-start` | Run by Claude Code, not by hand: reads the hook JSON on stdin, prints the digest of the session's repository (for Claude) and a summary line (for the terminal), or nothing; always exits 0 and reads the database read-only (never creates it; only a database left by an older version is migrated first). Adds `Tickler x.y.z available: run tickler upgrade` when the cached update check (written by `tickler upgrade` and the app) finds a newer version; no network call |
| `tickler statusline` | A Claude Code status line segment ([setup](#statusline)): reads the status line JSON on stdin (or `--cwd <dir>`), prints `⏰ 2 (1 overdue)` for the repository's reminders due today or overdue, or nothing; read-only, always exits 0 |
| `tickler upgrade` | Checks for a newer release and, for a Homebrew install, upgrades the cask and the skill ([details](#upgrade)) |
| `tickler version` | Prints the version (also `--version`) |
| `tickler import-apple --list Claude` | One-shot import of the open reminders of an Apple Reminders list, which is left untouched |

## statusline

`tickler statusline [--cwd <dir>]`

Prints one short segment for the repository of the session: `⏰ 2 (1 overdue)` or `⏰ 1`, counts only, no title and no color. Reminders waiting for an event are not counted. It prints nothing, and exits 0 without writing to stderr, when nothing is due, the input is empty or invalid, the database is missing or anything fails.

It runs every few seconds, so it opens the database read-only (no migration, no write, no notification) and uses no network or external tool except `git rev-parse` to find the repository. The folder comes from `cwd`, then `workspace.current_dir`, then `workspace.project_dir` of the JSON Claude Code sends on stdin. `--cwd <dir>` replaces stdin, for a caller that has no stdin.

Claude Code runs a single `statusLine` command, so there is no installer: add the segment to your own script. This reads the JSON once and passes it on:

```bash
#!/usr/bin/env bash
input=$(cat)
model=$(printf '%s' "$input" | jq -r '.model.display_name')
seg=$(printf '%s' "$input" | tickler statusline)
printf '%s%s\n' "$model" "${seg:+ | $seg}"
```

Without a script yet, `"statusLine": {"type": "command", "command": "tickler statusline"}` in `~/.claude/settings.json` shows only the segment.

## upgrade

`tickler upgrade [--check] [--json] [--relaunch]`

Always reads the latest version first: the Homebrew tap's cask for a Homebrew install, the latest GitHub release otherwise, and caches it in `update-check.json`. A failed read prints `error: could not read the latest version` and exits 1.

| Flag | Does |
|---|---|
| `--check` | Only checks. Prints `tickler 0.23.1 is up to date` or `tickler 0.24.0 is available (current 0.23.1): run tickler upgrade`; exits 0, or 10 when an update is available (nothing on stderr) |
| `--json` | With `--check`: `{channel, current, latest, releaseURL, updateAvailable}`. Otherwise the result: `{from, to, ok, step, finishedAt, target}` |
| `--relaunch` | Reopens Tickler.app when done, also when already up to date (the app passes it) |

Without `--check`, a Homebrew install runs `brew update`, quits Tickler.app if it runs (30 s at most, then the step `quit` fails), `brew upgrade --cask tickler`, then `tickler skill install --keep-edited` if a skill is installed (an edited skill is kept, and stderr says so), and prints `upgraded to 0.24.0`; a failed step prints its reason, then `error: upgrade failed at <step>` and exits 1; with `--json` it exits 1 and prints the result JSON on stdout and the reason on stderr. Another install prints `error: not installed with Homebrew, download <release page>` and exits 1. The command reopens the app it quit, also after a failed step; `--relaunch` opens it even if it was not running. Two upgrades never run at once: the second fails with `an upgrade is already running`.

Exit codes: `0` ok or up to date, `1` error, `10` update available (`--check` only). `update-check.json`, `upgrade-result.json` and `upgrade.lock` sit next to the database (`TICKLER_DB` moves them); the app logs the run to `~/Library/Logs/Tickler/upgrade.log`.

## add

`tickler add <title> [flags]`

| Flag | Value | Effect |
|---|---|---|
| `--at` | `"YYYY-MM-DD HH:MM"` or `"YYYY-MM-DD"` | Optional, earliest time. Default now. A bare day means the working start, or now when that is already past and the reminder is not fixed or auto-run |
| `--fixed` | none | Keeps exactly the `--at` time, never moved |
| `--duration` | `15m`, `1h`, `90m` | Length of the reminder. Default from `config` |
| `--deadline` | `"YYYY-MM-DD[ HH:MM]"` | Latest start. Not with `--fixed`, not before the start |
| `--when` | `merged`, `pipeline-green`, `pipeline-failed`, `approved`, `jira:done`, `jira:<status>` | Waits for that event on the links. Without `--at`, the deadline is 3 working days from the working start |
| `--notes` | `<text>` or `-` | Notes; `-` reads stdin |
| `--link` | `<url>` | Adds a link. Repeatable. Anything but an `http` or `https` URL is refused (exit 2) |
| `--session` | `<uuid>` | Claude session to resume. Defaults to `CLAUDE_CODE_SESSION_ID` |
| `--cwd` | `<dir>` | Folder of the session. Defaults to the current directory when a session is known (a relative or `~` path is stored absolute) |
| `--prompt` | `<text>` | First message to Claude on resume, 8000 characters at most (exit 2 beyond) |
| `--auto-run` | `read` or `write` | Runs the prompt on its own, once **Allow background runs** is on in the app (Settings > Sessions, off by default); until then the reminder notifies when due. Needs `--prompt` and a folder |
| `--fresh` | none | Resume starts a new session in the folder with the prompt; use it with a handoff file. Needs `--prompt` |
| `--availability` | `busy`, `free`, `default` | How its calendar event shows; `default` follows the app setting. Not with `--every` |
| `--claude-arg` | `--chrome`, `--model=<name>`, `--add-dir=<path>` | A flag for the `claude` command Tickler starts for it (see resume); repeatable. `--model opus` also works; `~` expands, the path must be absolute, and neither `/` nor the home folder itself. Any other flag is refused (exit 2). With `--every`, every occurrence gets it |
| `--every` | `day`, `weekday`, `week`, `<n>w`, `month`, `mon,thu` | Repeats it from `--at`, which it needs. With `--prompt`, every occurrence starts a fresh session. Not with `--when` or `--deadline` |
| `--until` | `"YYYY-MM-DD"` | End of the series |
| `--for` | `10d`, `8w`, `2mo` | End of the series, as a length |
| `--json` | none | JSON output |

## edit

`tickler edit <id> [flags]`

| Flag | Value | Effect |
|---|---|---|
| `--title` | `<text>` | New title |
| `--at` | `"YYYY-MM-DD HH:MM"` or `"YYYY-MM-DD"` | New time (also date-only) |
| `--duration` | `15m`, `1h`, `90m` | New length |
| `--fixed` / `--no-fixed` | none | Sets or clears the fixed time |
| `--deadline` | `"YYYY-MM-DD[ HH:MM]"` or `none` | `none` removes it. Not on a fixed reminder, and not before the start |
| `--notes` | `<text>` or `-` | New notes; `-` reads stdin |
| `--prompt` | `<text>` or `""` | `""` removes it; 8000 characters at most (exit 2 beyond) |
| `--when` | `<event>` or `""` | `""` removes it |
| `--auto-run` | `read`, `write`, `off` | Sets or turns off the auto-run |
| `--fresh` / `--no-fresh` | none | Sets or clears the fresh session |
| `--availability` | `busy`, `free`, `default` | Calendar availability. Not with `--series` |
| `--claude-arg` | `--chrome`, `--model=<name>`, `--add-dir=<path>`, or `""` | Replaces its claude flags; repeatable. `""` removes them |

## edit --series

`tickler edit <id> --series [flags]`

`<id>` is the series or one of its reminders. It changes a series and its future open occurrences not edited on their own.

| Flag | Effect |
|---|---|
| The `edit` flags except `--when` and `--deadline` | Same as above |
| `--every` | New repeat rule. Replaces those occurrences from the next match |
| `--until`, `--for` | New end of the series |
| `--at` | The time of day; the series keeps its days. Replaces those occurrences from the next match |

## config keys

`tickler config set <key> <value>`

| Key | Values |
|---|---|
| `scheduling` | `auto`, `place-only`, `off` |
| `working-days` | `mon-fri`, `mon,wed,fri` |
| `working-hours` | `09:30-19:30` |
| `default-duration` | `15m`, at most the working day |
| `lunch` | `off`, `45m@12:00-14:00` |

## resume

`tickler resume <id>`

- Focuses the tab of the reminder's Claude session in WezTerm, Ghostty or iTerm2, or reopens it with `claude --resume` in the reminder's folder.
- A session of the Claude desktop app opens in the app instead, through its `claude://code/continue` link, which carries no prompt.
- A resume prompt is sent as the first message of a reopened session, and typed without Return into a running one (WezTerm, iTerm2).
- A `--fresh` reminder skips all of this and starts a new session in its folder with `claude -- <prompt>`.
- A `--fresh` reminder created in the Claude desktop app opens the new session there instead (`claude://code/new`), with the prompt in its input waiting for Return; a terminal takes over if the app cannot open.
- `--claude-arg` flags go on `claude --resume <id> <flags> -- <prompt>`, `claude <flags> -- <prompt>` and the auto-run's `claude -p`. A running session keeps its own flags, and a desktop app session opens without them; a `--fresh` reminder with flags starts in a terminal, never in the desktop app.
- `TICKLER_TERMINAL=wezterm|ghostty|iterm` picks where new tabs open.

## Notes

- Completion: add `source <(tickler completion zsh)` to `~/.zshrc`; `tickler rm <Tab>` then lists open reminders as `id -- date title`.
- `--session` defaults to `CLAUDE_CODE_SESSION_ID`, and `--cwd` to the current directory when a session is known (a relative or `~` path is stored absolute).
- `--when` refuses a link Tickler cannot query (a Jira key not in capitals, a partial MR path) and a GitLab host `glab` has no login for: the reminder would otherwise wait until its deadline. `edit --notes` on a waiting reminder makes the same check on the links the new notes leave; pass `--when ""` with it to drop the trigger.
- Links come from the notes and from `--link`: `edit --notes` replaces the notes' links and keeps every `--link` one, even one the old notes also contained. Links saved by Tickler 0.14 or earlier count as `--link` ones.
- `edit` applies all its flags at once or none: a refused flag leaves the reminder untouched.
- Dates on the CLI take only the strict local formats `YYYY-MM-DD HH:MM` and `YYYY-MM-DD`.
- In a terminal, `list` prints a table grouped by Overdue, Today, Tomorrow, Later, and each id is a link that opens the reminder in the app (⌘-click in WezTerm, Ghostty or iTerm2). Piped, or with `NO_COLOR`, it prints one plain line per reminder.
- Exit codes: `0` ok, `1` runtime error, `2` usage error, `3` unknown id.
- `TICKLER_DB=<path>` (or the hidden `--db <path>`) points everything at another database.

## JSON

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
  "claudeArgs": ["--chrome"],
  "links": [{ "kind": "jira", "label": "OPS-2204", "url": "https://acme.atlassian.net/browse/OPS-2204" }]
}
```

| Field | Meaning |
|---|---|
| `due` | The planned time of a flexible reminder, the exact time of a fixed one |
| `notBefore` | The earliest time asked |
| `deadline` | The latest start, or null |
| `late` | True when no slot fits before the deadline |
| `trigger` | The awaited event |
| `firedReason` | Once the trigger fires, why (`MR !412 merged`) |
| `firedAt` | Once the trigger fires, the reminder is due at this time |
| `autoRun` | `read`, `write` or null; with a `trigger`, the run starts only once the event fires, and a deadline passed with the event still pending notifies like a plain reminder |
| `fresh` | True when Resume, and an auto-run, start a new session in `cwd` instead of continuing `sessionId` |
| `lastRun` | Null or `{state, verdict, headline, figures, nextStep, denials, startedAt, endedAt}` |
| `claudeArgs` | The `--claude-arg` flags as stored (`--model=opus`, `--add-dir=/abs/path`), `[]` when none |

Runs happen in Tickler.app only, never from the CLI; at most two start on their own at a time, the others wait for one to end (Run now is not held back). `read` runs only what your Claude Code allow rules already permit (`dontAsk`), so a broad allowlist widens it.

Link kinds: `gitlabMR`, `jira`, `grafana`, `slack`, `githubPR`, `other`.
