# Tickler Auto Upgrade Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tickler detects a new release, offers it in the app and the SessionStart digest, and installs it through `brew upgrade --cask tickler` with `tickler upgrade`.

**Architecture:** Pure pieces in `Sources/TicklerCore/Update/` (version parsing, channel detection, cache files, checker over an injected HTTP fetcher, upgrader over the existing `CommandRunning`). The CLI exposes them as `tickler upgrade`; the hook reads the cache only; the app runs the check on a timer and starts `tickler upgrade --relaunch` as a child writing to a log file, never waiting on it.

**Tech Stack:** Swift 6, SwiftPM (core and CLI), swift-argument-parser, Swift Testing, SwiftUI app built with XcodeGen.

**Spec:** `docs/superpowers/specs/2026-12-21-tickler-auto-upgrade-design.md`

## Global Constraints

- Deployment target macOS 14: `OSAllocatedUnfairLock`, no `Mutex`.
- Every external call has a timeout: HTTP 15 s, each brew step 600 s (`ProcessOutcome.run`, `LiveError.timedOut` on expiry).
- Version strings are strict semver `MAJOR.MINOR.PATCH`, optional leading `v`; anything else is discarded and never displayed.
- Homebrew latest version comes from `https://raw.githubusercontent.com/PixiBixi/homebrew-tap/HEAD/Casks/tickler.rb` (`version "x.y.z"` line); manual from `https://api.github.com/repos/PixiBixi/tickler/releases/latest` (`tag_name`).
- Files live next to the database (`URL(fileURLWithPath: TicklerDatabase.defaultPath(environment:)).deletingLastPathComponent()`), so `TICKLER_DB` isolates tests: `update-check.json`, `upgrade-result.json`, `upgrade.lock`. Log: `~/Library/Logs/Tickler/upgrade.log`.
- `tickler hook session-start` makes no network call and never fails.
- Digest text: fixed strings plus the validated version only; never starts with `!` or `/`.
- SwiftLint strict (line 140, complexity 15); zero warnings; app strings English plus French in `App/Resources/Localizable.xcstrings`; CLI output English only.
- `docs/cli.md` changes in the commit that changes the CLI; `docs/app.md` in the commit that changes the app.

## Review Focus

- The tap cask unreachable or returning HTML (GitHub outage, captive portal): the check yields nothing, no error banner, no cache overwrite. Test in Task 2 (`checkIgnoresGarbage`).
- Current version newer than the tap (a build from `main` after a bump, before the tap update): no update offered. Test in Task 1 (`newerCurrentIsNotAnUpdate`).
- `brew upgrade` succeeds but the skill reinstall fails: result `ok == false`, `step == "skill"`, and `--relaunch` still opens the app. Test in Task 3 (`skillFailureStillRelaunches`).
- A stale `update-check.json` after the upgrade (it says 0.24.0 is available while 0.24.0 runs): the digest must not announce it. Test in Task 5 (`noLineWhenCachedVersionIsCurrent`).
- A second `tickler upgrade` while one runs: exits 1 with "an upgrade is already running" and runs no brew step. Test in Task 3 (`lockRefusesSecondRun`).

---

### Task 0: Check the brew assumption by hand

**Files:** none.

- [ ] **Step 1:** With `/Applications/Tickler.app` running, from a terminal: `brew reinstall --cask tickler`. Expected: the app quits (Apple Event, no crash report in Console), brew finishes with exit 0, `/opt/homebrew/bin/tickler version` prints the same version. The app is not relaunched by brew.
- [ ] **Step 2:** Run the same command from a process that outlives its parent and writes to a file, to mimic the app's child: `nohup brew reinstall --cask tickler > /private/tmp/tickler-reinstall.log 2>&1 &`, then close the terminal tab. Expected: the log ends with brew's success line. If brew refuses because the app is running, stop and report: the spec's design does not hold.

### Task 1: Versions, channel and files

**Files:**
- Create: `Sources/TicklerCore/Update/ReleaseVersion.swift`, `Sources/TicklerCore/Update/InstallChannel.swift`, `Sources/TicklerCore/Update/UpdateFiles.swift`
- Test: `Tests/TicklerCoreTests/UpdateBasicsTests.swift`

**Interfaces:**
- Produces:
  - `public struct ReleaseVersion: Comparable, Codable, Sendable, CustomStringConvertible { init?(_ text: String); static let current: ReleaseVersion }` (`current` parses `Tickler.version`; description is `x.y.z`, no `v`).
  - `public enum InstallChannel: String, Codable, Sendable { case homebrew, manual; static func detect(fileExists: (String) -> Bool = FileManager.default.fileExists) -> InstallChannel; static func brewPrefix(fileExists:) -> String? }` (prefix `/opt/homebrew` then `/usr/local`, chosen by `<prefix>/Caskroom/tickler`).
  - `public struct UpdateCheck: Codable, Equatable, Sendable { checkedAt: Date; latest: ReleaseVersion; channel: InstallChannel; var updateAvailable: Bool { latest > .current } }`
  - `public struct UpgradeResult: Codable, Equatable, Sendable { from: ReleaseVersion; to: ReleaseVersion?; ok: Bool; step: String?; finishedAt: Date }` (`step` in `"update"`, `"upgrade"`, `"skill"`).
  - `public enum UpdateFiles { static func directory(environment:) -> URL; static func readCheck(environment:) -> UpdateCheck?; static func writeCheck(_:, environment:) throws; static func readResult(environment:) -> UpgradeResult?; static func writeResult(_:, environment:) throws; static func lockURL(environment:) -> URL }` (JSON, ISO 8601 dates, atomic write; a read error returns nil).

- [ ] **Step 1: Write the failing tests** in `UpdateBasicsTests`:
  - `parsesStrictSemver`: `ReleaseVersion("v0.24.0")?.description == "0.24.0"`; `ReleaseVersion("0.24")`, `ReleaseVersion("0.24.0-beta")`, `ReleaseVersion("<html>")`, `ReleaseVersion("1.2.3 ")` are nil.
  - `comparesNumerically`: `ReleaseVersion("0.10.0")! > ReleaseVersion("0.9.9")!`.
  - `newerCurrentIsNotAnUpdate`: an `UpdateCheck` whose `latest` is one patch below `.current` has `updateAvailable == false`; equal is false; one patch above is true.
  - `detectsChannel`: `detect { $0 == "/usr/local/Caskroom/tickler" } == .homebrew`, `brewPrefix` is `/usr/local`; nothing exists gives `.manual` and nil.
  - `filesRoundTrip`: with `TICKLER_DB` pointing into a temp dir, `writeCheck` then `readCheck` returns the same value; a file holding `garbage` reads nil.
- [ ] **Step 2:** `swift test --filter UpdateBasicsTests`. Expected: FAIL, types not found.
- [ ] **Step 3:** Implement the three files with the interfaces above.
- [ ] **Step 4:** `swift test --filter UpdateBasicsTests`. Expected: PASS. `make lint` clean.
- [ ] **Step 5:** Commit `feat(update): add release version, install channel and update files`.

### Task 2: Update checker

**Files:**
- Create: `Sources/TicklerCore/Update/UpdateChecker.swift`
- Test: `Tests/TicklerCoreTests/UpdateCheckerTests.swift`

**Interfaces:**
- Consumes: Task 1 types.
- Produces:
  - `public protocol HTTPFetching: Sendable { func get(_ url: URL) async throws -> Data }`
  - `public struct URLSessionFetcher: HTTPFetching` (ephemeral session, 15 s request timeout, non-2xx throws).
  - `public struct UpdateChecker: Sendable { init(fetcher: HTTPFetching, now: @Sendable () -> Date); func check(channel: InstallChannel) async -> UpdateCheck?; static let caskURL: URL; static let releasesURL: URL; static func releasePage(_ v: ReleaseVersion) -> URL }` (`releasePage` is `https://github.com/PixiBixi/tickler/releases/tag/v<x.y.z>`).
  - `static func parseCask(_ text: String) -> ReleaseVersion?` (first line matching `^\s*version "([^"]+)"`), `static func parseRelease(_ data: Data) -> ReleaseVersion?` (`tag_name`).

- [ ] **Step 1: Write the failing tests** with a `FakeFetcher` (dictionary URL to `Result<Data, Error>`):
  - `homebrewReadsCask`: cask text with `  version "0.24.0"` gives `latest == 0.24.0`, `channel == .homebrew`, `checkedAt == now`; the releases URL is never requested.
  - `manualReadsRelease`: `{"tag_name":"v0.24.0"}` gives `0.24.0`, `.manual`.
  - `checkIgnoresGarbage`: an HTML body, a cask without a version line, `{"tag_name":"latest"}` and a thrown error all give nil.
- [ ] **Step 2:** `swift test --filter UpdateCheckerTests`. Expected: FAIL.
- [ ] **Step 3:** Implement. The checker never writes the cache; callers do.
- [ ] **Step 4:** `swift test --filter UpdateCheckerTests`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(update): check the latest version from the tap or the releases`.

### Task 3: Upgrader

**Files:**
- Create: `Sources/TicklerCore/Update/Upgrader.swift`
- Test: `Tests/TicklerCoreTests/UpgraderTests.swift`

**Interfaces:**
- Consumes: Task 1 types, `CommandRunning.run(_:_:timeout:)`.
- Produces:
  - `public struct Upgrader: Sendable { init(runner: CommandRunning, brewPrefix: String, skillInstalled: Bool, relaunch: Bool, environment: [String: String], now: @Sendable () -> Date); func run(target: ReleaseVersion?) async throws -> UpgradeResult }`
  - `public enum UpgradeError: Error, CustomStringConvertible { case alreadyRunning }` (description `an upgrade is already running`).
  - Steps, each through the runner with `timeout: 600`: `<prefix>/bin/brew update --quiet`, `<prefix>/bin/brew upgrade --cask tickler`, then if `skillInstalled` `<prefix>/bin/tickler skill install`, then if `relaunch` `/usr/bin/open -a Tickler` whatever happened before. Brew steps run with `HOMEBREW_NO_ENV_HINTS=1` and `HOMEBREW_NO_INSTALL_CLEANUP=1` added to `environment` (the runner receives it through a `DirectRunner(timeout:environment:)` built by the caller; tests only check the commands).
  - The first failing step stops the chain (except relaunch) and is named in `step`; `to` is `target` on success, nil on failure. The result is written with `UpdateFiles.writeResult` before returning.
  - Locking: `flock(fd, LOCK_EX | LOCK_NB)` on `UpdateFiles.lockURL`, held for the whole run; failure throws `alreadyRunning` before any step and writes no result.

- [ ] **Step 1: Write the failing tests** with a `RecordingRunner` (an actor-backed log of command lines, a set of failing tools by suffix):
  - `runsStepsInOrder`: prefix `/opt/homebrew`, skill installed, relaunch: the recorded lines are exactly the four steps above; result `ok`, `to == target`, `step == nil`; `UpdateFiles.readResult` returns it.
  - `skipsSkillWhenNotInstalled`: no `tickler skill install` line.
  - `upgradeFailureStopsChain`: `brew upgrade` fails: no skill line, `ok == false`, `step == "upgrade"`, `to == nil`.
  - `skillFailureStillRelaunches`: skill fails, relaunch on: `open -a Tickler` recorded, `step == "skill"`.
  - `lockRefusesSecondRun`: hold the lock from the test (`flock` on `lockURL`), `run` throws `alreadyRunning`, zero lines recorded.
- [ ] **Step 2:** `swift test --filter UpgraderTests`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test --filter UpgraderTests`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(update): upgrade through Homebrew and reinstall the skill`.

### Task 4: `tickler upgrade`

**Files:**
- Create: `Sources/TicklerCLI/UpgradeCommand.swift`
- Modify: `Sources/TicklerCLI/CLIContext.swift` (context fields, `CLIError.exit(Int32)`), `Sources/TicklerCLI/TicklerCommand.swift` (register, map `.exit` to its code with nothing printed), `Tests/TicklerCLITests/CLIHarness.swift` (fake fetcher, channel, prefix, recording runner), `docs/cli.md`, `README.md` (main command list)
- Test: `Tests/TicklerCLITests/UpgradeCommandTests.swift`

**Interfaces:**
- Consumes: Tasks 1 to 3.
- Produces on `CLIContext`: `var httpFetcher: HTTPFetching = URLSessionFetcher()`, `var fileExists: @Sendable (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }` (feeds `InstallChannel.detect`/`brewPrefix` and the skill check on `ClaudeSkill.directory(environment:)`, symlink resolved), `var upgradeRunner: CommandRunning = DirectRunner(timeout: 600)`.
- Command: `upgrade` with `--check`, `--json`, `--relaunch`, plus `GlobalOptions`.
  - Always checks first and writes `update-check.json` when the check returned a value. Check failed: `error: could not read the latest version`, exit 1.
  - `--check`: text `tickler 0.23.1 is up to date` or `tickler 0.24.0 is available (current 0.23.1): run tickler upgrade`; `--json` `{"channel","current","latest","releaseURL","updateAvailable"}` sorted keys; exit 0 or 10.
  - Without `--check`, manual channel: `error: not installed with Homebrew, download <releasePage>`, exit 1. Up to date: `tickler 0.23.1 is up to date`, exit 0 (still relaunches with `--relaunch`, so the app the user clicked from comes back). Else runs `Upgrader`, prints `upgraded to 0.24.0` or `error: upgrade failed at <step>, see ~/Library/Logs/Tickler/upgrade.log`, exit 0 or 1; `--json` prints the `UpgradeResult`.

- [ ] **Step 1: Write the failing tests** (harness with fake fetcher, `fileExists` set to the Homebrew Caskroom path, recording runner):
  - `checkUpToDate`: cask at current version, `upgrade --check` exits 0, output `tickler <current> is up to date`, cache file written.
  - `checkAvailableJSON`: cask one minor above, `upgrade --check --json` exits 10, JSON `updateAvailable == true`, `releaseURL` ends `/releases/tag/v<latest>`.
  - `manualRefuses`: no Caskroom, `upgrade` exits 1, stderr contains `not installed with Homebrew`, no runner call.
  - `upgradeRuns`: update available, `upgrade` exits 0, runner saw `brew upgrade --cask tickler`, stdout `upgraded to <latest>`.
  - `checkFailure`: fetcher throws, exit 1, no cache file.
- [ ] **Step 2:** `swift test --filter UpgradeCommandTests`. Expected: FAIL.
- [ ] **Step 3:** Implement; reuse the semaphore bridge already used by `StatusCommand` for the async calls. Update `docs/cli.md` (command, flags, JSON, exit codes 0/1/10, files and log path) and the README command list.
- [ ] **Step 4:** `make test` and `make lint`. Expected: all pass. Then by hand: `.build/debug/tickler upgrade --check` prints the real tap version.
- [ ] **Step 5:** Commit `feat(cli): add tickler upgrade`.

### Task 5: Digest line and skill

**Files:**
- Modify: `Sources/TicklerCore/Hook/SessionDigest.swift` (`text` and `digest` gain `update: UpdateCheck? = nil`), `Sources/TicklerCLI/HookCommand.swift` (passes `UpdateFiles.readCheck(environment:)`), `skills/tickler/SKILL.md`, `Sources/TicklerCore/Skill/SkillContent.swift` (regenerated by `scripts/embed-skill.sh`), `docs/cli.md` (hook section)
- Test: `Tests/TicklerCoreTests/SessionDigestTests.swift` (existing suite), `Tests/TicklerCLITests/HookCommandTests.swift`

**Interfaces:**
- Consumes: `UpdateCheck` from Task 1.
- Line, appended last to `context`, and to `summary` when there is one: `Tickler <x.y.z> available: run tickler upgrade`. When nothing else produces output, the digest is that line alone (context and summary). No line when `update` is nil or `updateAvailable` is false.

- [ ] **Step 1: Write the failing tests**: `announcesUpdate` (no reminders, check one minor above: context equals the line), `noLineWhenCachedVersionIsCurrent` (check equal to current: digest nil with no reminders), and in `HookCommandTests` `hookReadsCachedCheck` (write the file in the harness's db directory, the hook JSON `additionalContext` contains the line).
- [ ] **Step 2:** Run both suites. Expected: FAIL.
- [ ] **Step 3:** Implement. SKILL.md gains one line under its SessionStart part: when the digest says `Tickler x.y.z available`, offer to run `tickler upgrade` and say it quits and relaunches the app. Run `scripts/embed-skill.sh`.
- [ ] **Step 4:** `make test`, `make lint`. Expected: PASS.
- [ ] **Step 5:** Commit `feat(hook): announce an available update in the session digest`.

### Task 6: App

**Files:**
- Create: `App/Sources/Services/UpdateController.swift`
- Modify: `App/Sources/Model/Preferences.swift` (two keys), `App/Sources/Model/AppModel.swift` (`let updates = UpdateController()`, start it in `start()`, call `updates.wake()` in the wake observer), `App/Sources/Views/SettingsView.swift` (an Updates section), `App/Sources/Views/MenuBarContent.swift` (the item), `App/Sources/Services/NotificationService.swift` (update banners and their action), `Sources/TicklerCore/Planning/NotificationPlanner.swift` (exclude the new prefix at lines 101 and 210), `App/Resources/Localizable.xcstrings`, `docs/app.md`

**Interfaces:**
- Consumes: `UpdateChecker`, `URLSessionFetcher`, `InstallChannel`, `UpdateFiles`, `UpdateCheck`, `UpgradeResult`.
- `Preferences`: `checkForUpdates: Bool` (key `checkForUpdates`, default true), `installUpdatesAutomatically: Bool` (key `installUpdatesAutomatically`, default false).
- `NotificationCategory.updatePrefix = "tickler.update"`: request ids `tickler.update@available-<x.y.z>`, `tickler.update@result-<finishedAt epoch>`; `userInfo["update"] = "<x.y.z>"` on the available banner, whose default action calls `AppModel.shared.updates.install()`.
- `@MainActor @Observable final class UpdateController`: `private(set) var available: UpdateCheck?`, `private(set) var installing: Bool`, `func start()`, `func wake()`, `func checkNow() async`, `func install()`.
  - `start()`: shows the last `UpgradeResult` once (UserDefaults key `lastShownUpgradeResult` holds its `finishedAt`): "Updated to x.y.z" or "Update failed at <step>" whose action opens the log; then checks if `checkForUpdates`, and schedules a 24 h `Timer`.
  - `wake()`: checks when the last check (`update-check.json` `checkedAt`) is older than 24 h.
  - After a check: write the cache; if an update is available, post the available banner once per version (UserDefaults key `notifiedUpdateVersion`), then if `installUpdatesAutomatically` and the channel is Homebrew, `install()`.
  - `install()`: manual channel opens `releasePage`. Homebrew: guard `!installing`; create `~/Library/Logs/Tickler/`; `Process` with `executableURL = <prefix>/bin/tickler`, arguments `["upgrade", "--relaunch"]`, `standardOutput` and `standardError` a `FileHandle(forWritingTo:)` on the log opened for append, `standardInput = FileHandle.nullDevice`; `run()` and never wait. `installing` is reset by the process' `terminationHandler` (on the main actor) if the app is still alive.
- Menu: when `available` is set, an item at the top, "Update to x.y.z" (Homebrew) or "Download x.y.z" (manual), disabled with "Updating..." while `installing`.
- Settings, section "Updates": the two toggles (the second disabled with the caption "Tickler was not installed with Homebrew" on the manual channel), a "Check Now" button, and the last check time.

- [ ] **Step 1:** Add `updatePrefix` to the planner exclusions and add a planner test `ignoresUpdateBanners` (a delivered `tickler.update@available-0.24.0` is neither removed nor mapped to a reminder). `swift test --filter NotificationPlannerTests`: FAIL, then implement, PASS.
- [ ] **Step 2:** Implement `UpdateController`, the preferences, settings, menu item and banners. French strings in `Localizable.xcstrings` for every new string.
- [ ] **Step 3:** `make app`. Expected: build succeeds with zero warnings. `make lint` clean.
- [ ] **Step 4:** `make dev`, then by hand: Settings shows the Updates section with "Tickler was not installed with Homebrew" (the dev app lives in `~/Applications`); "Check Now" fills the last check time; with `Tickler.version` temporarily lowered in a local, uncommitted edit, the menu shows "Download x.y.z" and one banner, which opens the release page. Revert the edit.
- [ ] **Step 5:** Update `docs/app.md` (Updates settings, menu item, banners, log path). Commit `feat(app): check for updates and install them through Homebrew`.

### Task 7: End-to-end on the next release

**Files:** none.

The Homebrew path can only be exercised against a newer tap version, so it is verified after this branch ships:

- [ ] **Step 1:** After the release carrying this feature is installed through brew and a later release exists (or with the tap's cask temporarily pointing at a newer published version on a local tap checkout, never pushed), click "Update to x.y.z" in the menu. Expected: the app quits, `~/Library/Logs/Tickler/upgrade.log` shows brew's upgrade, the app comes back on the new version (`tickler version`), one "Updated to x.y.z" banner, `~/.claude/skills/tickler/SKILL.md` matches the new binary's (`tickler skill install` reports it up to date).
- [ ] **Step 2:** Run `tickler upgrade` twice in parallel. Expected: the second exits 1 with `an upgrade is already running`.
