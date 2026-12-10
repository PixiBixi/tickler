# Ideas

Features considered but not scheduled. Each one goes through a spec in `docs/superpowers/specs/` before any code.

## Recurrence

`--every weekday 09:00`, `--every monday`: marking the reminder done creates the next occurrence. Covers daily checks that today have to be recreated by hand. Touches the model (one field), `done`, the skill and the app.

## Procrastination signal

`rescheduleCount` is already stored. Past a threshold (3 reschedules), the session digest and the app flag the reminder and suggest doing, delegating or dropping it.

## Review inbox

A watcher that creates a reminder when an MR or PR is assigned to the owner for review, instead of creating it by hand.

## Slack trigger

A reminder that fires when someone replies in a Slack thread. Needs a token and polling: the most expensive of the list.

## Next session in the repository

`--when session:here`: the reminder becomes due at the next Claude Code session opened in that repository. For "next time I work on platform, remind me to check the proxy timeout". Start by showing the reminder and its link in the session digest. The SessionStart hook already resolves the repository (`GitRoot`).

## Separate actions for an event and its deadline

"When the MR is approved, remind me to merge it. If it's still waiting on Thursday, remind me to chase the review." Tickler already supports an event with a fallback date. Let each outcome carry its own title and resume prompt so the reminder says what to do when it becomes due.

## Duplicate follow-ups

If Claude proposes chasing a review while an open reminder already tracks approval of the same MR, return the existing reminder so Claude can offer to update it. Start by matching the canonical MR or PR link and the kind of follow-up. Keep distinct tasks on the same link separate.

## Resume after a worktree is removed

Keep the repository identity, branch and MR or PR link with the reminder. If the original working directory is gone, offer to open an existing checkout of the same repository with the resume prompt. This keeps follow-ups usable after the worktree has been cleaned up.

## Done on event

`--done-when merged`: the reminder closes itself when the event fires instead of notifying, for "check the MR got merged" reminders that only need ticking. Reuses `TriggerWatcher` and `ReminderStore.fire`.

## Hold notifications during meetings

A notification due during a busy calendar event waits for the event to end. Calendar access is already granted; touches `NotificationPlanner`.

## New review threads trigger

`--when new-thread`: due when the unresolved discussion count of an MR goes up. The live status already reads it.

## Quick add from the clipboard

The global shortcut prefills the link when the clipboard holds an MR, PR or Jira URL that `LiveTarget` accepts.

## Metric follow-up

A reminder carrying a PromQL query: at the due date the card shows the value before and after, for the performance or cost check after a rollout. Needs `gcx` or a Prometheus endpoint, the most work of these.

## Spec drift

`docs/superpowers/specs/2026-10-06-tickler-session-start-hook-design.md` still shows the first digest format (ids as links, an "Elsewhere" line counting only overdue reminders). Update it to linked titles, the terminal summary and "due within the hour".
