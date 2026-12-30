# App reference

`Tickler.app` is the menu bar app: it notifies on time, shows the live status of linked MRs, tickets and PRs, and resumes the Claude session. Back to the [README](../README.md); commands are in [cli.md](cli.md).

## Menu bar

- Count of today's reminders (overdue included); the glyph turns solid while one is overdue.
- The popover shows the next reminder with Resume, Snooze and Done, then overdue, today, tomorrow and later.
- When a newer release exists, an item at the top reads **Update to x.y.z** (Homebrew install: runs `tickler upgrade --relaunch`, the app quits and comes back) or **Download x.y.z** (any other install, including a build outside `/Applications`: opens the release page); it reads "Updating..." while an upgrade runs.

## Window

- Views: Today, Next 7 Days, Overdue, All, Done.
- Projects come from the session folder, plus a Waiting group; each project has its own color in the sidebar, the rows and the detail.
- A 7-day strip filters on a day, with one dot per reminder (up to five); there is a search.
- Today and Next 7 Days open with a summary line: what is left today, then the next reminder and how many fall on its day. The next reminder is marked Next in the list.
- A row shows its first link as a tag (ticket key, MR or PR number), and the time on the right. Click its ring to mark it done.
- The foot of the list lists the shortcuts: ↑↓, `⌘↩`, `⌘R`, `⌘N`.
- A detail pane where title, date, notes and resume prompt edit in place. A summary grid shows when, how long and the calendar availability. Fixed time, deadline and auto-run stay behind one "+ Add" chip until one is set. A code block in the notes has a Copy button.
- The detail pane shows a reminder's claude flags (`--claude-arg`) as a read-only chip; change them with `tickler edit --claude-arg`. They apply when Resume or an auto-run starts `claude`, not to a running session or a Claude desktop app session; a fresh reminder with flags opens in a terminal.
- Deleting a reminder shows an Undo button for a few seconds, which brings it back and selects it again.

## Series

- A repeating reminder keeps 5 weeks of occurrences ahead (at least two), created by the CLI and the app.
- An open one closes as Skipped (shown in Done) once a later one comes due after its time, so a snoozed one lives until the next occurrence after its new time.
- One whose background run is still going stays open.
- The detail pane shows the rule with **Stop Repeating**.

## Notifications

- One per reminder at its time, with Resume Session, Snooze 15 min, Snooze 1 hour, Tomorrow 09:30, Reschedule (type "thursday 2pm" or "in 3h"), Open Ticket, Open Slack Thread or Open Link, Mark Done.
- Reminders missed while the Mac slept are notified on wake, as one summary beyond three.
- To keep them on screen until you act, set Tickler's alert style to **Persistent** in System Settings, Notifications.

## Live status

- For each linked GitLab MR, Jira issue or GitHub PR: pipeline, approvals, threads, conflicts, ticket status and assignee, checks.
- **Approve…** appears when GitLab says you may approve, and asks for confirmation first.
- Data comes from `glab`, `jira` and `gh`, refreshed when older than 2 minutes.
- GitLab links are only queried on hosts listed in glab's `config.yml` (plus `gitlab.com` and `GITLAB_HOST`), so a link to an unknown host never receives a token.
- A `GITLAB_TOKEN` from the environment or the login shell only goes to `GITLAB_HOST` (`gitlab.com` when unset): other hosts use glab's own login.
- A Jira link is only queried on the server jira-cli is set up for (`JIRA_SERVER`, else `server` in its config file); when neither can be read, every Jira link is queried.
- The Jira API token goes in Settings > Live Status, kept in the keychain and passed to `jira` as `JIRA_API_TOKEN`; without it, `jira` falls back to its own config and your login shell.
- Every 30 minutes and on wake, a reminder whose MRs, PRs and Jira issues are all merged, closed or done is marked done, with one notification per pass. Only a reminder whose links were still open when it was created or last checked gets closed: a follow-up on an already merged MR stays. The first pass runs a minute after launch. Left alone: reminders with a trigger (waiting or fired), a resume prompt, an auto-run or a repeat, and any with a link whose tool is off or did not answer. Reopen it from the Done list: it is not closed a second time.

## Suggestions

- A collapsible **Suggestions** section at the top of the reminder list proposes the open work no reminder links yet: your GitLab MRs and GitHub PRs, the ones waiting for your review, and Jira issues assigned to you in an in-progress status. Drafts are left out.
- Fetched with `glab`, `gh` and `jira` (only the tools that are on and installed) a minute after launch, every 30 minutes and on wake, 100 items per list at most. GitLab is asked on every host glab is logged in to. A Jira server with a port or a path in its URL is not asked.
- An item active in the last 14 days is listed, review requests first, and marked **Stalled** from 5 days without activity. Your older ones are only counted, one line per server that opens the web list; older review requests are not shown.
- Bot items (Renovate, Dependabot, GitLab access token users) are left out entirely. The section shows 5 rows, then **Show N more** lists them all until **Show Less** or the next launch; the header counts and **Ignore All** cover all of them.
- **Add** creates a flexible reminder linked to it, named by Tickler ("Follow MR !412", "Review PR #12"): the remote title is shown in the list and never stored. Your own MR or PR waits for its approval (trigger `approved`, due in 3 working days at the latest); a review or an issue is due now and placed by the schedule.
- A click on a row (or on an older-items line) opens it in the browser.
- **Ignore** and **Ignore All** hide items for good. The section is hidden in the Done view, during a search, and when it has nothing to show. The menu bar popover shows how many there are.

## Triggers

- Every 5 minutes while the app runs, reminders waiting for an event check their links; when it happens the reminder becomes due now and notifies with the reason.
- A link whose tool is off in Settings > Live Status, or on a GitLab host glab has no login for, is left out instead of holding the others; the detail pane names a tool that is off.
- **Stop Waiting** in the detail pane keeps the date and drops the event.

## Notch

- When turned on in Settings, the next reminder due within 5 minutes (adjustable) shows in a pill under the notch, or under the menu bar on a screen without one.
- It shows a countdown and a `+N` badge for the others; "now" for 5 minutes after its time.
- Waiting reminders are left out until their event fires, and the pill stays off full screen apps.
- A click opens the reminder, the MR/PR logo opens the first MR or PR link, the terminal icon resumes the session; each hides the pill until the reminder is rescheduled.

## Calendar

- Every open reminder from 7 days ago to 60 days ahead becomes an event of its duration (15 min by default).
- Free or Busy (the reminder's own choice, else the default from Settings), without alert, with a `tickler://open/<id>` link.
- An optional title prefix from Settings (for instance `[Tickler]`) goes before every event title.

## URLs

- `tickler://open/<id>` opens a reminder.
- `tickler://view/today|week|overdue|all|done` opens the window on that view.

## Keyboard

- `⌥⌘N`: new reminder from any app (Settings to change or turn it off).
- `⌘N`: new reminder.
- `⌘R`: resume the session.
- `⌘↩`: mark done.
- `⌘O`: open the window from the popover.

## Date fields

They accept French and English: `demain 9h30`, `lundi 10h`, `dans 2h`, `tomorrow 3pm`, `monday 10am`, `in 45 minutes`, `2026-10-06 10:00`.

## Updates

- The app checks once a day (at launch, then every 24 hours and on wake) when **Check for updates** is on, and posts one banner per new version; clicking it does what the menu item does.
- With **Install updates automatically** (Homebrew installs only), the upgrade starts as soon as a version is found.
- After an upgrade, one banner reports "Updated to x.y.z" or "Update failed at `<step>`", the latter opening `~/Library/Logs/Tickler/upgrade.log`.

## Settings

A sidebar lists the pages; the window keeps one size and a long page scrolls. A yellow dot marks a page that needs a look: notifications off, calendar access refused, an enabled tool that is not installed, Jira without a token, the skill or hook missing or out of date, an update available.

| Page | Setting | Default |
|---|---|---|
| Overview | One card per page: what is set, and in yellow what needs a look | Opens first; a click on a card opens its page |
| General | Notifications | Allowed or off. **Send Test** shows a banner at once, to check Focus and the alert style |
| General | Language | System, or force English or French (after a relaunch) |
| General | Appearance | System, or force Light or Dark (applies at once) |
| General | Open at login | Off |
| General | New reminder from anywhere | On, `⌥⌘N`: click the shortcut to record another one (needs `⌘`, `⌥` or `⌃`) |
| General | Show the next reminder near the notch | Off; 5 minutes before when on (1 to 120) |
| Schedule | Scheduling mode (automatic, place only, off), working days, working hours, default duration, lunch, busy calendars | Automatic, Mon-Fri, 09:30-19:30, 15 min, no lunch, none chosen. Flexible reminders are placed in free time outside the chosen calendars' events |
| Calendar | Copy reminders to | None. Pick a writable calendar, for instance a "Claude" calendar created in Google Calendar with its default notifications set to none |
| Calendar | Title prefix | None. Text put before the title of every calendar event (for instance `[Tickler]`), to spot them in a shared calendar. Changing it rewrites the events. Also asked during onboarding |
| Calendar | Events show as | Free. Busy blocks the time for whoever sees the calendar; a reminder can override it in its details or with `--availability`. Also asked during onboarding |
| Sessions | Terminal | Automatic: a running session is found in WezTerm, Ghostty or iTerm2; new tabs open in the first one running. Or pick one of those installed, which then always gets the new tabs. Ghostty 1.3 cannot tell which tab holds a session: Tickler brings Ghostty forward instead of the exact tab |
| Sessions | WezTerm binary | Found automatically in `/opt/homebrew/bin`, `/usr/local/bin`, then the app bundle |
| Sessions | Allow background runs | Off: a due auto-run reminder notifies like any other and starts nothing; its detail pane says so and **Run now** still works. On: the app runs its prompt in Claude Code at the due date |
| Live Status | `glab`, `jira`, `gh`, Jira API token | All tools on, no token. Each row shows the installed version; **Test** asks the tool who is logged in (`glab api user`, `gh api user`, `jira me`) |
| Live Status | Close a reminder when its links are finished | On |
| Live Status | Suggest reminders for open work | On: see [Suggestions](#suggestions) |
| Claude Code | Skill, Session Start Hook | Installs or updates them (same as `tickler skill install`, `tickler hook install`) |
| About | Check for updates, Install updates automatically | On; Off (and unavailable unless this is the Homebrew copy in `/Applications`). **Check Now** runs a check and shows the time of the last one |
| About | Setup assistant, Version | **Open Assistant…** shows the first launch screens again |

## Troubleshooting

| Symptom | Fix |
|---|---|
| After each upgrade, "Tickler wants to access key Tickler: Jira API token in your keychain" | Enter your password and click **Always Allow**, once per version. Without an Apple Developer account, macOS ties the keychain entry to the exact build, not to the signing certificate |
| Calendar, notifications or terminal access asked again after switching from a source build to the cask | Expected once: the two builds are signed with different certificates. Grant it again; later `brew upgrade`s keep it |
| A Jira card shows `jira: ...` instead of the ticket | Save the Jira API token in Settings > Live Status, or check `jira me` in a terminal |
