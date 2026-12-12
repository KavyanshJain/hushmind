# Moodlets

Open **Moodlets** from the journal sidebar. **Log Mood** (Shift–Command–M) opens a short form. Pick one or more words, or type a custom label. You can also add a note, an intensity from 1 to 5, and a link to a journal entry. The date and time are editable. Select a past day first to start a log for that date. Choose the pencil on a manual log to change it or delete it.

## Screenshots

These are Mac window captures from the isolated app with fictional entries.

| View | Warm light | Graphite |
| --- | --- | --- |
| Dashboard | [Today’s moods](screenshots/moodlets/dashboard-light.png) | [Today’s moods](screenshots/moodlets/dashboard-dark.png) |
| Journal activity | [Calendar](screenshots/moodlets/calendar-light.png) | [Calendar](screenshots/moodlets/calendar-dark.png) |
| Log Mood | [Manual entry](screenshots/moodlets/log-light.png) | [Manual entry](screenshots/moodlets/log-dark.png) |
| Insights | [Period comparison](screenshots/moodlets/charts-light.png) | [Period comparison](screenshots/moodlets/charts-dark.png) |
| Patterns | [Frequency and time of day](screenshots/moodlets/patterns-light.png) | [Frequency and time of day](screenshots/moodlets/patterns-dark.png) |

## Calendar and history

The calendar follows the Mac’s local calendar, weekday order and time zone. Pick a date to see its mood logs and journal entries. **Show Journal** switches to entry counts. **Today** returns to the current date. A day without observations has no mood assigned to it. A log with several labels preserves every label.

Open a linked entry to revisit the source text. Confirmed feelings come from entry review, where you can correct or dismiss them. **Exclude Entry** removes derived feelings from the dashboard. **Include Entry** restores the confirmed ones. A manual mood has its own identity and date. Removing its linked entry clears the link and preserves the mood. Deleting a manual mood preserves the journal.

## Reading Insights

Choose 7, 30 or 90 days, one year, or a custom range with inclusive start and end dates. The comparison uses the same number of calendar days immediately preceding that period. Each manual log and each confirmed feeling is one observation. Days represented count distinct local dates. Multiple labels on a log each contribute to their own label’s frequency, so the sum of frequencies can exceed the observation count. The time-of-day breakdown appears with at least five observations. Counts reflect how often you logged something. Gaps carry no interpretation.

## Local storage and performance

SQLite schema 4 adds manual observations and two timeline indexes for label searches and confirmed feelings. Triggers update the confirmed timeline in the same transaction as a review decision or deletion. The UI reads the selected month, up to ten observations and ten entries for the selected day, and eight recent observations. History and link searches use pages of twenty. Period statistics stream date and label data and reuse the result when only the selected day changes. The dashboard loads on demand, with no speech or language model.

## Reproduce on a Mac

Run these from a checkout with the offline speech assets and Xcode installed. The upgrade check extracts the published version 3 Swift sources from Git revision `e294ebf`. Tests use generated data, independent app identifiers and disposable vaults under the ignored build directory.

```sh
Tests/Moods/run.sh check
Tests/Moods/run.sh benchmark
Tests/Reminders/run.sh --delivery-quiet
scripts/verify-app.sh moods
scripts/verify-app.sh moodPictures
scripts/verify-app.sh moodLoad
scripts/verify-app.sh launch
scripts/verify-app.sh load
scripts/verify-app.sh reviewPictures
```

## Measurements and verification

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
