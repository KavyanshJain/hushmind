# Reminders

Choose **Tasks → New Task** to create a reminder directly. Enter a title, select a future date and time, and choose **Add Task**. Manual tasks live in the encrypted journal and have no source entry.

Saving a short written appointment such as “meeting with Alex at 11am today” offers an editable reminder. Confirm to add it to Tasks or cancel to keep just the entry. If the time has passed, choose a future time. For an existing entry, use **Review entry → Organise Entry**. Older reviews can use **Review Current Text** to pick up new suggestions.

The Tasks view shows pending and completed tasks. Mark a task Done, snooze it for 10 minutes, or reschedule it with an optional title edit. Tasks created from journal entries link back to the source. Settings contains a separate daily journal reminder with a manually chosen local time.

Hushmind requests notification permission after you confirm a task or set the daily reminder. Tasks and the daily setting remain saved if notifications are denied. Enable banners in macOS Notifications settings to receive visible alerts. Hushmind checks saved reminders again when the journal opens or the app becomes active.

macOS receives a generic message, an opaque task identifier, and the scheduled time. The original quote and edited title stay in the protected journal. Opening a notification shows the linked entry or, for a manual task, the task editor. Reschedule opens the task editor. Done and Snooze apply to the saved task. Actions received during launch wait for the journal to open. Hushmind removes alerts from Notification Center when a task is completed, moved, or its source entry is deleted. Overdue tasks stay visible in Tasks. The daily schedule uses macOS’s repeating local-calendar trigger.

## Verification

- `Tests/Reminders/run.sh` uses a fictional SQLite journal and simulated notifications. It covers explicit permission requests, denial, scheduling failures and retries, duplicate confirmations, stale actions, source routing, the close/reopen action queue, entry deletion, and daily repeats.
- `Tests/Reminders/run.sh --delivery` builds a separately identified and signed Hushmind Reminder Check app. Grant notifications to that test app in macOS Notifications settings to check registered actions, the repeating calendar request, and a single replacement request after rescheduling with new wording. The check also verifies delivery while the app is closed and removal of the delivered notification when its task is completed.
- `Tests/Reminders/run.sh --delivery-quiet` runs the same delivery check with another test bundle using provisional permission. This mode verifies delivery to Notification Center. Banner presentation and real action-button clicks require desktop verification.
