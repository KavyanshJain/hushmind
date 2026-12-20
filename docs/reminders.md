# Reminders

A clear time correction can replace an earlier request in the same entry. An example, cancellation or ambiguous correction can suppress the alert. Short phrasing and unrecognised verbs can also miss an intended reminder. Check Tasks for important deadlines. [Build 9 upgrade rules](consent-3.2b.2.md) apply only to untouched pending automatic alerts.

Build 11 recognises conversational withdrawals in the same entry, including “I'm all set now, don't remind me.” A short named topic such as “forget the uniform reminder” must identify a single action and time. Ambiguous topics can leave alerts active. Check Tasks for important changes. Journal text cannot cancel a reminder saved in another entry or override manually edited tasks.

A day before a list can apply to multiple actions. A day alone stays silent. Explicit future requests can use spoken times such as “quarter past ten AM” or “seven this evening”. Indirect references, long corrections or competing times can leave the task silent or undated. Check important times in Tasks.

Choose **Tasks → New Task** to create a reminder directly. Enter a title, select a future date and time, and choose **Add Task**. Manual tasks live in the encrypted journal and have no source entry.

A clear personal commitment or appointment enters Tasks automatically. “Meeting with Alex at 11am today” uses the entry’s local day without creating an alert. “Before Friday” is an exclusive boundary. An ambiguous clock never becomes an automatic alert. You can choose **Set Reminder** later. Only an explicit, supported request with a future time can schedule an automatic notification.

The Tasks view shows pending and completed tasks. Mark a task Done, snooze it for 10 minutes, or reschedule it with an optional title edit. Tasks created from journal entries link back to the source. Settings contains a separate daily journal reminder with a manually chosen local time.

Automatic processing never requests macOS permission. Use **Enable Notifications** in Tasks when available, create a manual reminder or set the daily reminder. Tasks remain saved on denial. Enable banners in macOS Notifications settings for visible alerts. Hushmind checks saved reminders again when the journal opens or the app becomes active.

macOS receives a generic message, an opaque task identifier, and the scheduled time. The original quote and edited title stay in the protected journal. Opening a notification shows the linked entry or, for a manual task, the task editor. Reschedule opens the task editor. Done and Snooze apply to the saved task. Actions received during launch wait for the journal to open. Hushmind removes alerts from Notification Center when a task is completed, moved, or its source entry is deleted. Overdue tasks stay visible in Tasks. The daily schedule uses macOS’s repeating local-calendar trigger.

## Verification

- `Tests/Reminders/run.sh` uses a fictional SQLite journal and simulated notifications. It covers explicit permission requests, denial, scheduling failures and retries, duplicate confirmations, stale actions, source routing, the close/reopen action queue, entry deletion, and daily repeats.
- `Tests/Reminders/run.sh --delivery` builds a separately identified and signed Hushmind Reminder Check app. Grant notifications to that test app in macOS Notifications settings to check registered actions, the repeating calendar request, and a single replacement request after rescheduling with new wording. The check also verifies delivery while the app is closed and removal of the delivered notification when its task is completed.
- `Tests/Reminders/run.sh --delivery-quiet` runs the same delivery check with another test bundle using provisional permission. This mode verifies delivery to Notification Center. Banner presentation and real action-button clicks require desktop verification.
