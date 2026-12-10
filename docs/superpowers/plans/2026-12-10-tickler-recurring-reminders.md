# Recurring Reminders Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A `series` describes a repeat rule once; its occurrences are real reminders created over a rolling 35-day horizon, missed ones collapse to `skipped`, and the series can be edited or stopped.

**Architecture:** A pure `SeriesRule` and `SeriesGenerator` in `Sources/TicklerCore/Series/` compute occurrence dates. `ReminderStore+Series.swift` owns every series write (create, top-up with skip, edit, stop) in single transactions. The CLI tops up at store open, the app on each reload; planners see occurrences as ordinary reminders and are not changed.

**Tech Stack:** Swift 6, GRDB, swift-argument-parser, Swift Testing, SwiftUI (app).

**Spec:** `docs/superpowers/specs/2026-12-10-tickler-recurring-reminders-design.md`

## Global Constraints

- macOS 14 target; no `Mutex` (use `OSAllocatedUnfairLock`).
- SwiftLint strict: line length 140, cyclomatic complexity 15; zero warnings in `make test` and `make app`.
- Tests use the fixed clock Thursday 2026-10-01 10:45 Europe/Paris (`Fixture`, `CLIHarness`).
- CLI output English only; app strings English with French in `App/Resources/Localizable.xcstrings`.
- Every DB change goes through `ReminderStore`; every write posts the change (`onChange()`).
- Horizon: `max(now + 35 days, date of the 2nd occurrence after now)`, never past `until`.
- `--until` inclusive day; `--for` measured from the first occurrence; not both.
- With `--every`: `--when` and `--deadline` refused; `--prompt` implies `--fresh` (needs a folder).
- `SkillContent.swift` is generated: edit `skills/tickler/SKILL.md`, run `scripts/embed-skill.sh`.
- Commits: Conventional Commits, signed, one per task.

## Review Focus

- A Mac asleep 3 working days: one open occurrence of the series afterwards, two skipped, no second auto-run (Task 3 test `topUpAfterThreeDaysSkipsAllButLatest`).
- CLI and app topping up concurrently: no duplicate occurrence date (Task 3 test `topUpTwiceInsertsOnce`).
- `--every month` from Jan 31: Feb 28, Mar 31, never drifting to the 28th (Task 1 test `monthClampsWithoutDrift`).
- DST end on 2026-10-25 in Europe/Paris: a 09:45 daily series stays 09:45 local (Task 1 test `dailyKeepsLocalTimeAcrossDST`).
- `edit --series` after a snooze: the snoozed (detached) occurrence keeps its time and text (Task 4 test `seriesEditLeavesDetachedAndPast`).

---

### Task 1: Rule, bound and generator (pure)

**Files:**
- Create: `Sources/TicklerCore/Series/SeriesRule.swift`, `Sources/TicklerCore/Series/SeriesGenerator.swift`
- Test: `Tests/TicklerCoreTests/SeriesGeneratorTests.swift`

**Interfaces:**
- Produces:
  - `public enum SeriesRule: Equatable, Sendable { case daily; case weeks(Int); case monthly; case weekdays(Set<Int>) }` (weekday numbers as `Calendar` `.weekday`, 1 = Sunday).
  - `public static func parse(_ text: String, workingDays: Set<Int>) -> SeriesRule?` accepting `day`, `weekday` (resolved to `workingDays`), `week`, `<n>w` (n 1...52), `month`, comma lists of `mon,tue,wed,thu,fri,sat,sun`.
  - `public var canonical: String` (`day`, `1w`/`2w`, `month`, `mon,tue,...` in week order) and `init?(canonical:)`; `weekday` is stored as its list.
  - `public enum SeriesBound { public static func until(for text: String, from first: Date, calendar: Calendar) -> Date? }` parsing `<n>d`, `<n>w`, `<n>mo`, returning the end of that day.
  - `public enum SeriesGenerator { public static func dates(rule: SeriesRule, anchor: Date, after: Date?, through horizon: Date, until: Date?, calendar: Calendar) -> [Date] }`: occurrences strictly after `after` (nil = from anchor inclusive), up to `horizon`, never past `until`.
  - `public static func horizon(rule: SeriesRule, anchor: Date, now: Date, calendar: Calendar) -> Date` = later of `now + 35 days` and the 2nd occurrence after `now`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func weekdayFromThursday() // anchor 2026-10-01 09:45, rule weekdays(Mon-Fri), through 2026-10-07 23:59 → Oct 1, 2, 5, 6, 7 at 09:45
@Test func everyTwoWeeksOnAnchorWeekday() // anchor Thu 2026-10-01, weeks(2) → Oct 1, Oct 15, Oct 29
@Test func monthClampsWithoutDrift() // anchor 2027-01-31 09:00, monthly → Jan 31, Feb 28, Mar 31, Apr 30
@Test func dailyKeepsLocalTimeAcrossDST() // anchor 2026-10-24 09:45, daily → Oct 25 and 26 both 09:45 Europe/Paris
@Test func untilIsInclusiveAndStops() // until = SeriesBound.until(for: "1w", from: Oct 1) → last date Oct 8, none after
@Test func afterExcludesAlreadyGenerated() // after = Oct 5 09:45 → first result Oct 6
@Test func horizonCoversTwoMonthlyOccurrences() // monthly anchor Oct 1, now Oct 1 10:45 → horizon >= Dec 1 09:45
@Test func parseAndCanonicalRoundTrip() // "weekday" with Mon-Fri → canonical "mon,tue,wed,thu,fri"; "2w" ↔ weeks(2); "thu,mon" → "mon,thu"; "0w", "fortnight", "" → nil
```

- [ ] **Step 2: Run** `swift test --filter SeriesGeneratorTests`. Expected: FAIL, `SeriesRule` not found.
- [ ] **Step 3: Implement** `SeriesRule`, `SeriesBound`, `SeriesGenerator` as above. Compute the n-th occurrence from `anchor` with `calendar.date(byAdding:)` from the anchor each time (never from the previous date), so month clamping does not drift and local time survives DST.
- [ ] **Step 4: Run** `swift test --filter SeriesGeneratorTests`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(series): repeat rules and occurrence dates`

### Task 2: Schema, model and the skipped status

**Files:**
- Create: `Sources/TicklerCore/Series/Series.swift`
- Modify: `Sources/TicklerCore/Store/TicklerDatabase.swift` (migration after `v8-schedule-log-index`), `Sources/TicklerCore/Model/Reminder.swift:7-11` (Status) and fields, `Sources/TicklerCore/Store/ReminderStore.swift:71-85` (list), `Sources/TicklerCore/Store/ReminderStore+Edit.swift:115` (reopen), every `switch` over `Reminder.Status` in `Sources/`
- Test: `Tests/TicklerCoreTests/SeriesStoreTests.swift`

**Interfaces:**
- Produces:
  - `public struct Series: Codable, Hashable, Sendable, Identifiable, FetchableRecord, PersistableRecord` with `id, rule (String canonical), anchorAt, until: Date?, status: Series.Status (.active, .stopped, .ended), title, notes, links: String (JSON array of explicit URLs), sessionId: String?, cwd: String?, resumePrompt: String?, autoRun: String?, fresh: Bool, durationMinutes: Int, fixed: Bool, generatedThrough: Date?, createdAt, updatedAt`; `var parsedRule: SeriesRule?`.
  - `Reminder.seriesId: String?`, `Reminder.occurrenceAt: Date?`, `Reminder.detached: Bool = false`.
  - `Reminder.Status.skipped`; `public var isClosed: Bool` (`.done`, `.skipped`).
  - `ReminderFilter(status: .done)` returns done and skipped rows, ordered by `doneAt` desc.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func migratesFromV8WithNoSeries() // migrate upTo "v8-schedule-log-index", insert a row as FreshStoreTests does; after open: seriesId nil, occurrenceAt nil, detached false
@Test func doneFilterIncludesSkipped() // one done (doneAt 10:00), one skipped (doneAt 10:30) → list(status: .done) == [skipped, done]
@Test func rescheduleReopensSkipped() // skipped row rescheduled → status .open, doneAt nil
```

- [ ] **Step 2: Run** `swift test --filter SeriesStoreTests`. Expected: FAIL.
- [ ] **Step 3: Implement** migration `v9-series`: table `series` (columns above, `id` primary key), `reminder` columns `seriesId TEXT REFERENCES series(id)` with an index, `occurrenceAt DATETIME`, `detached BOOLEAN NOT NULL DEFAULT 0`. List: `.done` filters `status IN ('done','skipped')`. Reopen in `rescheduled` uses `isClosed`. Add `.skipped` to every status switch in `Sources/` (CLI table shows `skipped`).
- [ ] **Step 4: Run** `make test`. Expected: PASS, no warnings.
- [ ] **Step 5: Commit** `feat(store): series table and skipped status`

### Task 3: Create a series, top up, skip missed occurrences

**Files:**
- Create: `Sources/TicklerCore/Store/ReminderStore+Series.swift`
- Test: `Tests/TicklerCoreTests/SeriesStoreTests.swift`

**Interfaces:**
- Consumes: Task 1 generator, Task 2 model.
- Produces:
  - `public struct SeriesDraft: Sendable { rule: SeriesRule; anchorAt: Date; until: Date?; template: ReminderDraft }` (template `dueAt` ignored, `trigger` and `deadline` must be nil).
  - `@discardableResult public func addSeries(_ draft: SeriesDraft) throws -> (series: Series, first: Reminder)`: inserts the series, then tops it up in the same transaction.
  - `@discardableResult public func topUpSeries() throws -> Bool` (true when it wrote anything): for each `.active` series, inserts missing occurrences up to the horizon, filtering the update on the `generatedThrough` it read; sets `.ended` once past `until`; then the skip pass.
  - `public func series(_ id: String) throws -> Series?`, `public func activeSeries() throws -> [Series]`.
- Occurrence fields: `occurrenceAt = date`; `fixed` → `dueAt = date`, else `dueAt = notBefore = date`; `fresh`, `sessionId`, prompt, autoRun, duration, notes, links from the template; links inserted through `LinkExtractor.links` as `add` does.
- Skip pass: for each series, open occurrences ordered by `occurrenceAt`; every one older than the latest occurrence whose `occurrenceAt <= now`, with `dueAt < now` and no `AutoRun` in state `running`, becomes `.skipped` with `doneAt = now`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func addSeriesCreatesHorizon() // weekdays Mon-Fri from 2026-10-01 09:45 fixed → 25 occurrences through 2026-11-05, first.dueAt == anchor, all seriesId set
@Test func topUpTwiceInsertsOnce() // addSeries, then topUpSeries() twice at the same now → count unchanged, returns false
@Test func topUpExtendsAsTimeMoves() // store at now + 7 days → occurrences now reach now + 42 days
@Test func boundedSeriesEnds() // until Oct 8 → 6 occurrences, series.status == .ended
@Test func topUpAfterThreeDaysSkipsAllButLatest() // daily from Oct 1 09:45, store at Oct 4 10:00 → Oct 1, 2, 3 skipped, Oct 4 open
@Test func runningAutoRunIsNotSkipped() // Oct 1 occurrence with startRun state running, now Oct 2 10:00 → Oct 1 still open
@Test func finishedRunIsSkipped() // Oct 1 run finished (succeeded), now Oct 2 10:00 → Oct 1 skipped
@Test func snoozedOlderWaitsForItsTime() // Oct 1 snoozed to Oct 2 14:00, now Oct 2 10:00 → Oct 1 open; at Oct 2 15:00 → skipped
@Test func flexibleOccurrenceGetsNotBefore() // fixed false → notBefore == occurrenceAt == dueAt
```

- [ ] **Step 2: Run** `swift test --filter SeriesStoreTests`. Expected: FAIL.
- [ ] **Step 3: Implement** in `ReminderStore+Series.swift`; one `database.pool.write` per call, `onChange()` only when something was written.
- [ ] **Step 4: Run** `swift test --filter SeriesStoreTests`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(store): create series and keep their horizon`

### Task 4: Detach, edit the series, stop it

**Files:**
- Modify: `Sources/TicklerCore/Store/ReminderStore+Series.swift`, `Sources/TicklerCore/Store/ReminderStore+Edit.swift` (`edit`, `snooze`/`reschedule` set `detached` when `seriesId != nil`)
- Test: `Tests/TicklerCoreTests/SeriesStoreTests.swift`

**Interfaces:**
- Produces:
  - `public struct SeriesChanges: Sendable { rule: SeriesRule?; anchorAt: Date?; until: Date??; template: ReminderChanges }`.
  - `@discardableResult public func editSeries(_ seriesId: String, _ changes: SeriesChanges) throws -> Series`: updates the series; rule or anchor change → delete future open non-detached occurrences (`occurrenceAt > now`), reset `generatedThrough` to the last kept one, set `anchorAt` to the next match after now, top up. Otherwise rewrite those occurrences' template fields; a `fixed` or `durationMinutes` change resets `dueAt` to `occurrenceAt` (and `notBefore` when flexible) and clears `notifiedAt`.
  - `public func stopSeries(_ seriesId: String) throws`: status `.stopped`, deletes future open non-detached occurrences.
  - `public func seriesId(forReminderOrSeries id: String) throws -> String` (accepts either id; throws `StoreError.notFound`).

- [ ] **Step 1: Write the failing tests**

```swift
@Test func editOneOccurrenceDetaches() // edit title of Oct 2 → detached true, series title unchanged
@Test func snoozeDetaches()
@Test func seriesEditLeavesDetachedAndPast() // detach Oct 6, edit series title at now Oct 1 10:45 → Oct 2+ open non-detached renamed, Oct 1 (past) and Oct 6 unchanged
@Test func ruleChangeRegenerates() // weekday → "mon,thu" → no future Tue/Wed/Fri occurrence left, detached ones kept
@Test func fixedChangeResetsPlacement() // flexible occurrence moved by reschedule-free planner write (set dueAt +2h directly), series fixed true → dueAt == occurrenceAt, notifiedAt nil
@Test func stopKeepsHistory() // stop at Oct 5 10:00 with Oct 1 done → Oct 1 kept, no open occurrence after now, series.status .stopped, topUpSeries adds nothing
```

- [ ] **Step 2: Run** `swift test --filter SeriesStoreTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the three store calls; reuse `ReminderChanges` merging from `ReminderStore+Edit.swift` for the template fields.
- [ ] **Step 4: Run** `swift test --filter SeriesStoreTests`. Expected: PASS.
- [ ] **Step 5: Commit** `feat(store): edit and stop a series`

### Task 5: CLI

**Files:**
- Modify: `Sources/TicklerCLI/AddCommand.swift`, `Sources/TicklerCLI/MutationCommands.swift` (`EditCommand`), `Sources/TicklerCLI/CLIContext.swift:68` (`openStore` tops up), `Sources/TicklerCLI/ReminderCard.swift` (series line in `show`), `Sources/TicklerCLI/TicklerCommand.swift:26` (register)
- Create: `Sources/TicklerCLI/SeriesCommand.swift` (`series list`, `series stop <id>`)
- Test: `Tests/TicklerCLITests/SeriesCLITests.swift`

**Interfaces:**
- Consumes: Tasks 1-4.
- `add --every <rule> [--until DATE | --for 8w]`; `edit <id> --series [--every] [--at] [--until|--for]` plus the existing edit flags; `series list [--json]` (id, rule canonical, until, next occurrence); `series stop <id>`.
- `show` line: `Repeats: <canonical> until YYYY-MM-DD` (or `until stopped`).

- [ ] **Step 1: Write the failing tests**

```swift
@Test func addEveryWeekdayCreatesSeries() // add "Revue IRM" --at "2026-10-02 09:45" --every weekday --fixed --json → series.rule "mon,tue,wed,thu,fri", first.dueAt 2026-10-02 09:45
@Test func everyRefusesWhenAndDeadline() // --when merged → code != 0, err mentions --every; same for --deadline
@Test func everyWithPromptForcesFresh() // --prompt x --cwd /tmp/p → occurrence fresh true; without --cwd and without session folder → error
@Test func untilAndForAreExclusive()
@Test func unknownRuleIsRefused() // --every fortnight → error listing the accepted forms
@Test func showPrintsSeriesLine()
@Test func seriesListAndStop() // list --json has 1 active; stop <occurrence id> → list empty, `list --due all` has no future occurrence
@Test func editSeriesRenamesFuture()
@Test func anyCommandTopsUp() // series created, harness clock +7 days, `list --due all --json` reaches the new horizon
```

- [ ] **Step 2: Run** `swift test --filter SeriesCLITests`. Expected: FAIL.
- [ ] **Step 3: Implement.** `openStore` calls `topUpSeries()` once after opening (failures are reported, never swallowed). Add runs `context.runSchedule(store, cause: .reminderAdded, ...)` once for the series. Help text for each new flag lists its accepted values.
- [ ] **Step 4: Run** `make test && make lint`. Expected: PASS, no warnings.
- [ ] **Step 5: Commit** `feat(cli): recurring reminders`

### Task 6: App

**Files:**
- Modify: `App/Sources/Model/AppModel.swift:173` (`reload` tops up before reading), `App/Sources/Views/ReminderDetailView.swift` (series line and **Stop Repeating**), `App/Sources/Model/AppModel.swift` (`stopSeries(_:)` action), Done list row label for skipped (`App/Sources/Views/ReminderListView.swift`), `App/Resources/Localizable.xcstrings`
- Every app `switch` over `Reminder.Status`.

**Interfaces:**
- Consumes: `topUpSeries()`, `series(_:)`, `stopSeries(_:)`, `Reminder.Status.skipped`.
- Strings (EN / FR): "Every %@ until %@" / "Tous les %@ jusqu'au %@", "Every %@" / "Tous les %@", "Stop Repeating" / "Arrêter la répétition", "Skipped" / "Sauté". Rule shown as: day "day"/"jour", weekday list as localized short weekday names, `Nw` "N weeks"/"N semaines", month "month"/"mois".

- [ ] **Step 1: Implement** the reload top-up (off the main actor, as the other store writes), the detail line, the button calling `AppModel.stopSeries`, the skipped label.
- [ ] **Step 2: Run** `make app`. Expected: build succeeds, zero warnings.
- [ ] **Step 3: Run** `make dev`, create `tickler add "test" --at "<today+1> 09:45" --every weekday --for 2w` with `.build/debug/tickler`, check the Next 7 Days view shows the occurrences, the detail line, and that Stop Repeating removes the future ones.
- [ ] **Step 4: Commit** `feat(app): show and stop a series`

### Task 7: Skill and README

**Files:**
- Modify: `skills/tickler/SKILL.md`, `Sources/TicklerCore/Skill/SkillContent.swift` (generated), `README.md` (CLI table: `add` flags, `edit --series`, `series list|stop`; App table: Stop Repeating)

- [ ] **Step 1:** Skill: recurring asks ("tous les lundis", "chaque jour ouvré", "pendant 2 mois") use one `add --every` with `--until`/`--for`, never several `add`; recurring work with a prompt gets a folder (fresh sessions).
- [ ] **Step 2: Run** `scripts/embed-skill.sh && make test`. Expected: PASS (`SkillVersionTests` included).
- [ ] **Step 3: Commit** `docs(skill): recurring reminders`
