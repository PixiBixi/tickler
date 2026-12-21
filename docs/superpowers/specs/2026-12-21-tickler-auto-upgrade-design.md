# Tickler design: auto upgrade

## Goal

Today a release reaches the user only when they remember to run `brew upgrade --cask tickler` then `tickler skill install`. Tickler should notice a new release on its own, offer it in the menu bar, and install it in one click (or automatically, if the user opts in), without ever leaving the app, the CLI and the skill on different versions.

## Scope

In:

- A version check, daily and on wake in the app, on demand in the CLI.
- `tickler upgrade`: upgrades through Homebrew, reinstalls the skill, optionally relaunches the app.
- In the app: a menu item when an update is available, one notification per new version, two settings, the result of the last upgrade.
- A SessionStart digest line when an update is available.

Out (non-goals):

- Replacing the app bundle from inside the app (Sparkle or a homemade downloader).
- Installing anything for a non-Homebrew install (`make dev`, a zip copied by hand): those get a notification with the release link only.
- Downgrades, pre-releases, release channels.

Anti-goals: an app newer than the CLI (or the reverse) on the same SQLite file; Homebrew believing an old version is installed; an upgrade that kills itself halfway and leaves no app running; any network call in `tickler hook session-start`.

## Approaches

| | Approach | Trade-off |
|---|---|---|
| **A** | **Detect in Tickler, install through `brew upgrade --cask`** | **Chosen.** App and CLI move together, Homebrew stays the source of truth, the cask and `release.yml` do not change. Needs the upgrade to run detached, since the app quits during the upgrade |
| B | Sparkle self-update, cask marked `auto_updates true` | The CLI lives in `Caskroom/tickler/<version>/tickler`: Sparkle would update the app only, leaving the CLI behind on the same database, and brew's recorded version would go stale. Fixing that means a second update channel for the CLI |
| C | Notify only | Smallest, but keeps the manual `brew upgrade` plus `tickler skill install` the user forgets |

## Version source

Two sources, picked by install channel:

| Channel | Detected by | Latest version read from |
|---|---|---|
| Homebrew | `/opt/homebrew/Caskroom/tickler` or `/usr/local/Caskroom/tickler` exists | The cask in the tap: `https://raw.githubusercontent.com/PixiBixi/homebrew-tap/HEAD/Casks/tickler.rb`, its `version "x.y.z"` line |
| Manual | anything else | `https://api.github.com/repos/PixiBixi/tickler/releases/latest`, its `tag_name` |

Why the tap for Homebrew: `release.yml` publishes the GitHub release, then dispatches the cask bump to the tap. Between the two, `brew upgrade` would answer "already up to date"; reading the cask means Tickler only offers what brew can install.

The fetched value is parsed as strict semver `MAJOR.MINOR.PATCH` (optional leading `v`) and compared to `Tickler.version` (`Sources/TicklerCore/Version.swift`). Anything else is discarded, never displayed. HTTPS through `URLSession`, no token, 15 s timeout; a failure is silent and retried at the next check.

The last result is cached in `~/Library/Application Support/Tickler/update-check.json` (`checkedAt`, `latest`, `channel`). The app and `tickler upgrade --check` write it; the digest only reads it.

## CLI

`tickler upgrade`:

| Flag | Effect |
|---|---|
| (none) | Checks, then upgrades if a newer version exists |
| `--check` | Checks only. Exit 0 up to date, 10 update available |
| `--json` | With `--check`: `{"current","latest","channel","updateAvailable","releaseURL"}` |
| `--relaunch` | After a successful upgrade, `open -a Tickler` (also on failure, so the app comes back) |

Upgrade steps, Homebrew channel, each through `ProcessOutcome.run` with a 10 minute timeout (brew is slow, the 60 s default would cut it):

1. `brew update --quiet`: brew's own auto-update is throttled to once a day and may not have seen the new cask.
2. Quit a running Tickler.app: SIGTERM (a normal quit, #90), then wait up to 30 s. Past that the upgrade stops at step `quit`. The app is found with `pgrep -a`: without it pgrep hides its ancestors, so the app that started the upgrade.
3. `brew upgrade --cask tickler`.
4. If `~/.claude/skills/tickler` exists (symlink followed; the place `tickler skill install` writes): `<brew prefix>/bin/tickler skill install` (the new binary, not the running one, which still embeds the old skill).
5. Write `~/Library/Application Support/Tickler/upgrade-result.json` (`from`, `to`, `ok`, `step` that failed, `finishedAt`).

`brew` is found at `/opt/homebrew/bin/brew` or `/usr/local/bin/brew`, not through `PATH` (the app's detached run has no shell `PATH`). Manual channel: prints the release URL, exits 1 ("not installed with Homebrew"). The app never runs `tickler upgrade` on the manual channel.

Without `--check`, `--json` prints the content written to `upgrade-result.json`. Exit codes: 0 upgraded or already up to date, 1 failure (manual channel included), 10 only with `--check`.

Concurrency: `tickler upgrade` takes an exclusive `flock` on `~/Library/Application Support/Tickler/upgrade.lock`; a second run exits 1 with "an upgrade is already running". The app also does not start one while its own child is alive.

Facts the design rests on (checked on 0.23.1):

- The cask (`PixiBixi/homebrew-tap`, `Casks/tickler.rb`) has `app "Tickler.app"`, `binary "tickler"`, `uninstall quit: "io.github.pixibixi.tickler"` and no `auto_updates`: brew asks the app to quit through Apple Events, except when brew runs inside that app (`hosting_brew?` in `abstract_uninstall.rb`), and a terminal without the Automation grant cannot quit it either. An end-to-end run on 2026-12-21 left the old process running on the replaced bundle, so `tickler upgrade` quits the app itself. macOS App Management did not block the replacement.
- `binary "tickler"` links `<brew prefix>/bin/tickler` to `Caskroom/tickler/<version>/tickler`. The running CLI is that old file; brew deletes it mid-run, which macOS allows (the mapped inode stays valid). Steps after the upgrade call `<brew prefix>/bin/tickler`, now the new binary.
- The SessionStart hook in the Claude settings calls `/opt/homebrew/bin/tickler hook session-start`, a stable path: nothing to rewrite after an upgrade.
- A `make dev` build carries the real version from `Version.swift` and sits in `~/Applications`, outside the Caskroom: manual channel, notification only, never a loop.

The plan starts with a manual check of the first fact: `brew upgrade --cask tickler` (or a reinstall) with the app running, from a detached child of the app, and the child's log after the app quits.

## App

- **Check**: at start, every 24 h, and on wake if the last check is older than 24 h. Setting "Check for updates" (default on).
- **Offer**: a menu bar menu item "Update to x.y.z", and one notification per new version (remembered in UserDefaults), whose action starts the upgrade. Manual channel: same item and notification, opening the release page.
- **Auto install**: setting "Install updates automatically" (default off, disabled when the channel is manual). When on, a detected update starts the upgrade without asking.
- **Running the upgrade**: `tickler upgrade` quits the app mid-upgrade, so the app never waits on it. It starts `<brew prefix>/bin/tickler upgrade --relaunch` as a child `Process` whose stdout and stderr are a file handle on `~/Library/Logs/Tickler/upgrade.log` (no pipe: a pipe whose reader died would kill brew with SIGPIPE), with `HOMEBREW_NO_ENV_HINTS=1`, and does not wait. The child outlives the app.
- **Result**: at start, if `upgrade-result.json` is newer than the last one shown, the app shows it once: a notification "Updated to x.y.z", or on failure one naming the failed step with an action opening the log.

Strings in English with French translations in `Localizable.xcstrings`.

## SessionStart digest

When `update-check.json` says a newer version exists, one line: `Tickler x.y.z available: run tickler upgrade`. Built from fixed text and the semver-validated version only, so it follows the rules in "Text that reaches Claude". No network in the hook; a missing or unreadable cache file means no line.

## Skill

One line in `skills/tickler/SKILL.md`: when the digest announces an update, offer to run `tickler upgrade` (it quits and relaunches the app). Then `scripts/embed-skill.sh`.

## Docs

`docs/cli.md` (the command, flags, JSON, exit codes, files), `docs/app.md` (settings, menu item, notifications), README main command list.

## Left to the builder

- Where the update state lives in the app (an `UpdateStore` next to `LiveStatusStore` or inside `AppModel`).
- The file layout under `Sources/TicklerCore/Update/` and how fetching is injected for tests (the CLI tests use `CLIHarness` with a fixed clock; network and processes must be faked there).
- Whether the menu item sits at the top or near Settings.
