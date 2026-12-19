# Moodlets

Open **Moodlets** from the journal sidebar. **Log Mood** (Shift–Command–M) opens a short form. Pick one or more words, or type a custom label. You can also add a note, an intensity from 1 to 5, and a link to a journal entry. The date and time are editable. In Calendar, select a past day to start a log for that date. The editor heading shows the date when backdating. Insights always starts a new log at the current local time. A future selection also defaults to now. The picker and store reject future timestamps. Editing starts with the saved timestamp. Returning to Moodlets, crossing midnight or changing system time zones resets Calendar to today and keeps the Insights range. Choose the pencil on a manual log to change it or delete it.

**Detected in your own words** marks an automatically detected explicit feeling. Legacy inferred labels are separate. Neither counts as confirmed until you choose to confirm or edit it. [Source details](consent-3.2b.2.md) cover dismissal and history.

## Screenshots

These are Mac window captures from the isolated app with fictional entries.

| View | Warm light | Graphite |
| --- | --- | --- |
| Dashboard | [Today’s moods](screenshots/moodlets/dashboard-light.png) | [Today’s moods](screenshots/moodlets/dashboard-dark.png) |
| Journal activity | [Calendar](screenshots/moodlets/calendar-light.png) | [Calendar](screenshots/moodlets/calendar-dark.png) |
| Backdating | [Dated editor](screenshots/moodlets/backdate-light.png) | [Dated editor](screenshots/moodlets/backdate-dark.png) |
| Complete history | [Newest first](screenshots/moodlets/history-light.png) | [Newest first](screenshots/moodlets/history-dark.png) |
| Log Mood | [Manual entry](screenshots/moodlets/log-light.png) | [Manual entry](screenshots/moodlets/log-dark.png) |
| Insights | [Period comparison](screenshots/moodlets/charts-light.png) | [Period comparison](screenshots/moodlets/charts-dark.png) |
| Patterns | [Frequency and time of day](screenshots/moodlets/patterns-light.png) | [Frequency and time of day](screenshots/moodlets/patterns-dark.png) |

## Calendar and history

The calendar follows the Mac’s local calendar, weekday order and time zone. Pick a date to see its mood logs and journal entries. **Show Journal** switches to entry counts. **Today** returns to the current date. A day without observations has no mood assigned to it. A log with several labels preserves every label.

**History** and **View all** under Recent observations open all dates, newest first. Recent shows up to eight observations across the whole timeline. Day details remain limited to the selected day. In Insights, **View Observations** uses the active range. Select a bar or use **Explore intervals** or **Explore labels** to see contributing records. **All History** clears that sheet’s filter and preserves your Insights selection.

Open a linked entry to revisit its source. New inferred observations appear directly and are labelled **Inferred from journal**. Choose the pencil to confirm, change or remove one. Excluding a source hides confirmed observations and clears automatic ones. Dismissals survive later processing. Removing a source clears a manual log’s link and preserves the log. Deleting a manual mood preserves the journal.

## Reading Insights

Choose 7, 30 or 90 days, one year, or a custom range with inclusive start and end dates. The comparison uses the same number of calendar days immediately preceding that period. Each manual log and each visible inferred or confirmed feeling counts once. Days represented count distinct local dates. Multiple labels on a log each contribute to their own label’s frequency, so the sum of frequencies can exceed the observation count. The time-of-day breakdown appears with at least five observations. Counts reflect how often you logged something. Gaps carry no interpretation.

## Local storage and performance

SQLite schema 4 adds manual observations and two timeline indexes for label searches and confirmed feelings. Schema 7 uses the same indexed timeline for new inferences and updates it in the transaction that confirms, dismisses or deletes an observation. Old suggestions stay hidden. The UI reads the selected month, up to ten observations and ten entries for the selected day, and eight recent observations. History uses the existing date and label indexes and holds twenty records per page. One extra row determines whether Next is available. Link searches also fetch twenty at a time. Period statistics stream date and label data and reuse the result when only the selected day changes. The dashboard loads on demand, with no speech or language model.

## Reproduce on a Mac

Run these from a checkout with the offline speech assets and Xcode installed. The upgrade check extracts the published version 3 Swift sources from Git revision `e294ebf`. Tests use generated data, independent app identifiers and disposable vaults under the ignored build directory.

```sh
Tests/Moods/run.sh check
Tests/Moods/run.sh benchmark
Tests/Reminders/run.sh --delivery
Tests/Reminders/run.sh --delivery-quiet
scripts/verify-app.sh moods
scripts/verify-app.sh moodPictures
HUSHMIND_VISUAL_MODE=accessibility scripts/verify-app.sh moodPictures
scripts/verify-app.sh moodLoad
scripts/verify-app.sh launch
scripts/verify-app.sh load
scripts/verify-app.sh reviewPictures
```

## Milestone 3.1.1 verification

On the M5 MacBook Air with 16 GB, the isolated Mac app passed a populated upgrade, a sealed relaunch, review exclusions and corrections, rapid range and month switching, task creation, typed capture, voice fixture import and local transcription. No schema change was needed. The speech fixture used repeated public audio. No personal microphone input was captured.

| Mac app measurement | 3.1 | 3.1.1 |
| --- | ---: | ---: |
| Median sealed launch, five runs | 711 ms | 624 ms |
| Fresh volume with 50,000-entry import | 2.648 s | 2.785 s |
| Open Moodlets | 108 ms | 81 ms |
| 48 month changes, p95 | 36 ms | 40 ms |
| Moodlets idle CPU, one core | 0.248% | 0.102% |
| Search under transcription, p95 | 167 ms | 159–167 ms |
| Native typing and scrolling, p95 | 0.90 / 0.47 ms | 0.92 / 0.40 ms |
| Early post-transcription CPU, one core | 0.47% | 0.89–2.54% |

The 3.1.1 dashboard opens on today with the benchmark’s historical Insights range. Monthly navigation took 4 ms longer at p95 and stayed under 100 ms. Across three runs, CPU immediately after transcription varied over the first 15 seconds. In the final run it dropped from 0.89% to 0.46% of one core over a second 15-second interval. Typing and scrolling figures use that final run. The standalone SQLite benchmark measured 1.47 ms p95 across 100 all-history reads of 20 records through offset 7,920, with 8,113 observations. Label-filtered pages took 0.09 ms p95. Tests include equal timestamps, records 31, 91 and 400 days old, future rejection, midnight rollover and time zone changes.

### Accessibility

Automated AppKit input exercised Shift–Command–M, Escape and Command–Return. In-process accessibility inspection covered the fictional window’s navigation order, dates, counts, mood names, editor fields, intensity choices, history controls and chart labels. Calendar numbers count observations even when labels repeat. Calculated text contrast on the journal paper was 14.88 to 1 in light and 12.91 to 1 in dark. Muted text and all four accent choices reached at least 5.97 to 1. Window captures covered both appearances and a 730 by 510 point layout. A separate Mac app pass applied SwiftUI’s reduced motion and reduced transparency settings only to the QA view. The run opened a chart interval using the **Explore intervals** disclosure and its button. The app exposed **Explore labels** as well. This checks the alternative to hitting small bars. It does not verify speech output. No system accessibility preferences were changed.

For a live walkthrough, use the QA app below with VoiceOver enabled. Navigate the calendar, listen for today, the selected day, labels and counts, then open Log Mood with Shift–Command–M. Traverse custom label, date, intensity, note and link with the keyboard. Return with Escape, open Insights and check both disclosure lists, the history filter and the page buttons. Verify that focus returns to the originating control after dismissal.

### Notifications

Both the ordinarily authorized and quiet test bundles verified delivery through macOS Notification Center while closed. Editing left one pending request. Relaunch recovered the edited task, and completing it cleared the delivered notification. Simulated responses covered denial fallback, source routing, Snooze, Done, stale actions and cancellation. Calendar calculations exercised both New York daylight-saving changes and Kolkata time. No system clock or notification preferences were changed.

To check actual banners and actions with fictional tasks, quit other Hushmind copies and start the isolated app from the repository after running the QA scripts. Use its default QA vault so macOS opens the same vault on a notification click.

```sh
unset HUSHMIND_QA_DIR HUSHMIND_QA_PHASE HUSHMIND_QA_FIXTURE
qa="$PWD/.build/Acceptance/Hushmind.app"
test "$(plutil -extract CFBundleIdentifier raw "$qa/Contents/Info.plist")" = app.hushmind.acceptance && open "$qa"
```

1. In the QA app, choose Tasks → New Task, enter “Water the fictional garden” and set a time two minutes ahead. Quit via the menu bar. If banners are unavailable, stop without changing preferences.
2. Check that one banner appears. Click the banner body and confirm the matching task or source opens.
3. Repeat with a new fictional reminder. Choose **Snooze 10 Minutes** from the banner options. Check the updated due time in Tasks, then choose **Done** on the next notification. Reopen the QA app and confirm completion.

## Original Milestone 3.1 measurements and verification

The Mac UI run exercised navigation, linked source opening, editing a multi-label log with Command–Return, switching calendar modes, selecting custom dates and opening the records behind both chart types. We checked the two appearances and a narrow window. A separate signed app registered a repeating request and one edited task. macOS delivered a quiet notification while that app was closed. Completing the task removed the notification. Banner presentation and clicking notification actions were not tested.

Measured on the M5 MacBook Air with 16 GB. The instrumented Release app used an isolated encrypted journal. The large Moodlets fixture contains 50,000 fictional entries and 8,113 visible observations over nearly eight years, including 6,250 manual logs. The separate search workload uses the established 50,000 longer journal entries and a 30-minute WAV assembled by repeating the public whisper.cpp sample.

| Actual app check | Result |
| --- | ---: |
| Journal start to visible rows and Quick Capture, five sealed launches | 711 ms median, 686–744 ms |
| First vault creation, import and migration in that test | 2.648 s |
| Opening Moodlets after journal readiness, one populated 30-day view | 108 ms |
| Monthly navigation to data and display, 48 changes across 4,080 observations | 36 ms p95 |
| Idle CPU with Moodlets visible over 10 seconds, after 4 seconds of settling | 0.248% of one core |
| Search during local transcription, including debounce, 25 searches | 167 ms p95 |
| Native text insertion and scrolling during transcription | 0.90 ms and 0.47 ms p95 |
| Typed save to Quick Capture closing | 106 ms |
| Wall time to transcribe the 30-minute repeated speech fixture | 16.74 s |
| Idle CPU over the first 15.8 seconds following transcription | 0.47% of one core |

The initial Moodlets timer runs from posting the sidebar click through published data and an AppKit display pass. The navigation timer starts at the app’s month selection handler and ends after the corresponding data and display pass. It excludes pointer travel and animations. The first-time import result includes creating a new encrypted volume and copying the entire benchmark fixture. The sealed launches reuse the volume and OS caches.

Standalone checks used real SQLite and the production data layer in a temporary directory. Warm search measured 67 ms p95 across 960 queries. The separate eight-year fixture measured 0.92 ms p95 for monthly snapshots, 17.36 ms for the full-period summary and 0.14 ms for filtered pages. A native AppKit load harness recorded 716 MiB peak simultaneous physical footprint for host and helper and estimated 4.08 J and 48.52 J respectively. These figures describe that harness and the local speech helper.

The app upgraded a populated v3 vault, retained edited and original text, corrected feelings, a dismissal, an exclusion, queued speech, linked and standalone tasks, the daily time and a custom recording duration. After relaunch it retrieved the edited multi-label log and transcribed the queued public fixture. The standalone store tests include deletion, re-inclusion, Unicode matching, date boundaries, leap days, daylight-saving transitions and pagination. The reminder unit suite simulates notification responses. The Mac app checks cover task creation, appointment suggestions, cancellation and keyboard submission. The test app used local input events and its own window captures. A full VoiceOver walkthrough remains outstanding.
