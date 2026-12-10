# Tickler design: recurring reminders

## Goal

Some reminders come back on a rule: the daily IRM alert review on working days, the weekly oncall report. Today Claude recreates them by hand. A series lets one `tickler add` describe the rule once, optionally bounded ("for 2 months"), and keeps its next weeks visible in the views and the calendar, so a look 3 or 4 weeks ahead shows them.

Combined with auto-run, a series is a schedule for Claude: "every working day at 09:45, run the IRM review in read mode".

## Scope

In:

- A `series` row holding the rule, the bound and the template of the occurrences.
- Real occurrences (ordinary `reminder` rows) created over a rolling horizon.
- Collapsing missed occurrences, so a sleeping Mac never piles up reviews or runs.
- Editing one occurrence, or the series and its future open occurrences; stopping a series.
- CLI flags, the detail pane line and Stop Repeating in the app, the skill.

Out (non-goals):

- Editing the rule or template from the app (CLI only for now).
- Exceptions calendars, holidays, "last Friday of the month", "every 2nd Tuesday".
- `--when` event triggers on a series: refused, an event has no defined occurrence to attach to.

Anti-goals: a closed Mac that wakes up to several notifications or several auto-runs of the same series; a weekly reminder that drifts a week later every time it is done late.

## Approaches

| | Approach | Trade-off |
|---|---|---|
| A | One open occurrence, the next created when it closes | Smallest change, but nothing beyond the next occurrence is visible in "Next 7 Days" or the calendar. Rejected: the user wants to see 3 to 4 weeks ahead |
| **B** | **Series row plus real occurrences over a rolling horizon** | **Chosen.** Notifications, calendar, placement, auto-run and per-occurrence actions work unchanged. Costs a series table, a generator, and "edit the series" rewriting its future rows |
| C | One row whose due date advances on done | Loses the Done history and stacks runs on one id |
| D | One real occurrence, later ones computed in views | Every view and planner must merge virtual and real rows, and any action on a future one must materialize it first. Touches the reconcile path everywhere |

## Rule and bound

`--every` takes:

| Value | Occurrences |
|---|---|
| `day` | Every day |
| `weekday` | The working days from `config` (default Mon-Fri) |
| `week`, `<n>w` | Every n weeks, on the weekday of `--at` |
| `month` | Every month, on the day of `--at`; a day the month lacks falls on its last day |
| `mon,thu`, ... | Those weekdays every week |

The time of day comes from `--at`; the first occurrence is the first match at or after `--at`. Occurrence dates are computed from the rule and the first date (never from the done date), in the configured time zone, so a DST change keeps 09:45 at 09:45.

Bound, optional: `--until "YYYY-MM-DD"` (inclusive day) or `--for <n>d|<n>w|<n>mo`, measured from the first occurrence. Not both. No bound means the series runs until stopped.

## Data

Migration `v9-series`:

- Table `series`: `id`, `rule` (canonical string, e.g. `weekday`, `2w`, `mon,thu`), `anchorAt` (first occurrence), `until` (nullable), `status` (`active`, `stopped`, `ended`), the template columns copied to each occurrence (title, notes, explicit links, cwd, resumePrompt, autoRun, fresh, durationMinutes, fixed), `generatedThrough` (last occurrence date created), `createdAt`, `updatedAt`.
- `reminder.seriesId` (nullable, indexed), `reminder.occurrenceAt` (nullable: the date the rule gave this occurrence, never moved by the planner, snooze or edit) and `reminder.detached` (bool, default false: true once the occurrence was edited or snoozed on its own). Ordering, skip and "future" in `edit --series` key on `occurrenceAt`, never on `dueAt`.
- An occurrence follows the template's `fixed`: a fixed one gets `dueAt = occurrenceAt`; a flexible one gets `dueAt = notBefore = occurrenceAt` and the planner places it as any flexible reminder.
- `weekday` is stored as the canonical weekday list read from the working days at creation (e.g. `mon,tue,wed,thu,fri`); a later settings change does not touch existing series.
- `Reminder.Status` gains `skipped`, done-like everywhere: listed in the Done view and by `list --status done`, sorted by `doneAt`, reopened by a reschedule like a done row.

Sessions, to avoid re-reading a growing conversation with a cold prompt cache on every occurrence:

- Series with a prompt: `fresh` is forced (a cwd is required, as for `--fresh` today). Each occurrence, resumed or auto-run, starts a new session in the folder with the prompt only.
- Series without a prompt: the template keeps the creating `sessionId`, so Resume continues that session, only when the user clicks it.

`deadline` is not part of the template; `notBefore` is set per occurrence (see below).

## Generation

`SeriesGenerator` (core, pure): given a series, `generatedThrough` and now, returns the occurrence dates to create, up to `max(now + 35 days, 2nd future occurrence)`, never past `until`. `ReminderStore.topUpSeries` inserts them and advances `generatedThrough` in one transaction, filtering on the `generatedThrough` it read (a concurrent CLI and app never insert the same date twice). A series whose last date is past `until` becomes `ended`.

Runs: right after `tickler add --every` creates the series; at the start of every CLI command that opens the store; in the app on each reload (Darwin notification, every minute, wake). The planners then see the new rows as any other reminder.

## Missed occurrences

An open occurrence becomes `skipped` once a later occurrence of the same series comes due after its own `dueAt`. A snoozed (or planner-placed) occurrence therefore lives until the next occurrence after its new time (with `doneAt` set) in the same pass as the top-up. Exception: an occurrence with an auto-run in state `running` is never skipped. One whose run finished but was not reviewed (still open) is skipped like any other; its result stays readable from the Done view. Catch-up at start and on wake therefore finds at most one due occurrence per series, so it notifies once and starts at most one auto-run.

A skipped occurrence shows in the Done view, labelled skipped, with its run result if it had one.

## Editing and stopping

- `tickler edit <id>` on an occurrence: edits that row only and sets `detached`.
- `tickler edit <id> --series`: edits the series template (and `--every`, `--at`, `--until`, `--for`), then rewrites every future, open, non-detached occurrence; a change of rule or time of day (`--every`, `--at`) deletes those occurrences and regenerates from the next match after now. A `fixed` or duration change resets their `dueAt` to `occurrenceAt` (and `notBefore` when flexible), clears `notifiedAt`, and lets the planner place them again. Past and detached rows stay, and a day that keeps a detached open occurrence gets no new one.
- `tickler snooze`, `done`, `delete` act on one occurrence. Snooze sets `detached`.
- `tickler series stop <id>` (series or occurrence id): status `stopped`, deletes future open non-detached occurrences, keeps the past and the detached ones.
- `tickler series list`: active series with rule, bound, next occurrence. `--json`.

## CLI

`tickler add` gains `--every`, `--until`, `--for`. With `--every`, `--when` and `--deadline` are refused, and `--prompt` implies `--fresh` (so it needs a folder). `add --json` returns the series and its first occurrence. `show` prints the series line (`Repeats every weekday until 2027-02-10`). `list` is unchanged (it shows real rows).

## App

- Detail pane: one line under the date, "Every weekday until 10 Feb" (localized EN/FR), and a **Stop Repeating** button that runs the same store call as `series stop`.
- Done view: skipped occurrences with a skipped label.
- A new `Reminder.Status` case means `make app` must build: every switch over the status gets its case.

## Skill

`skills/tickler/SKILL.md`: when the user asks for something recurring ("tous les lundis", "chaque jour ouvré", "pendant 2 mois"), use `--every` with `--until`/`--for`; never several `add` calls. Regenerate `SkillContent.swift` with `scripts/embed-skill.sh`.

## Testing

- `SeriesGenerator`: each rule, month-end clamping, DST in Europe/Paris, bound reached, horizon for a monthly rule.
- Store: top-up idempotent under the `generatedThrough` filter; skip of missed occurrences, never a running auto-run; edit `--series` leaves detached and past rows; stop.
- CLI through `CLIHarness` with the fixed clock: add with each flag, the refusals, `series list`, `show`.

## Left to the builder

Exact column types and indexes, the `series` id format (reuse `ReminderID`), the wording of CLI output, where in the CLI startup the top-up runs, the view label for skipped.
