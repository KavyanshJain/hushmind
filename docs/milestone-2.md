# Everyday journaling on the Mac

Choose **Review entry** beside a saved passage in Journal, or open the passage and press **Shift–Command–R**. Choose **Organise Entry** to organise its current wording. Saving a thought takes no extra steps. Review keeps the original transcript or writing, the current edit, generated passages and your own edited organisation distinguishable. Excluding an entry removes it from analysis and from confirmed feeling history.

**Feelings** shows the labels you confirmed. **Tasks** shows confirmed reminders, including ones for which macOS notification permission was denied. Open the source from either page to revisit the saved entry and its quoted passage. In **Settings**, choose a daily time for a recurring journal reminder.

Organisation is an English extractive rules engine. It groups the speaker’s actual wording and can abstain. Speech uses the existing OpenAI multilingual Whisper base model through whisper.cpp. New entries remember their capture time zone. Milestone 1 stored timestamps without a zone, so an older entry uses the Mac’s local calendar when first reviewed. Read the [analysis fixtures and footprint](review-analysis.md), [notification behaviour and privacy](reminders.md) and [speech provenance and local model options](speech.md).

The actual Mac app was exercised using local mouse and keyboard events to open Review, exclude and reinclude an entry, organise it, confirm a reminder, accept a feeling, return to the source, snooze and complete a task, and set and clear the recurring notification. The same run captured both appearances using fictional content.

| Appearance | Review | Reminder |
| --- | --- | --- |
| Warm light | [Review sheet](screenshots/review/review-light.png) | [Confirmation](screenshots/review/reminder-confirm-light.png) |
| Graphite | [Review sheet](screenshots/review/review-dark.png) | [Confirmation](screenshots/review/reminder-confirm-dark.png) |

## Populated upgrade and retention

The upgrade fixture compiles the original store and models directly from commit `6890b1b`. It writes two typed entries and a completed fictional voice entry, checks that the SQLite schema is version 1, and copies the database and audio into a disposable encrypted app vault. The production schema migration adds review, feelings and task records without regenerating original text or the FTS index.

The optimized QA app opened the existing entry, kept “sent the application” as an accomplishment and “Maybe I’ll call Sam” as a possibility, accepted “Overloaded” as a correction to “scattered”, and resolved the single Maya reminder for 11 AM on the following day. Reanalysis preserved edited organisation and the corrected feeling. After immediate audio expiry and a process relaunch, the saved task still linked to its source. Standalone store tests exercised dismissal, exclusion, deletion, failed-job retention and recordings one second either side of the 30-day boundary, including the cutoff itself.

An additional app run used macOS speech synthesis to record the same fictional passage. The bundled Whisper model recognised “scattered”, the completed application and the tentative call to Sam. It produced one dated reminder but heard “Maya” as “my via”. Editing the title at confirmation is important when a name is misheard. The English baseline fixture passed again; both synthetic code-switched fixtures still missed natural Romanized Hinglish. Naturally spoken mixed-language evaluation and a local Oriserve Apex comparison remain on the roadmap.

The separate signed reminder fixture registered one updated request after editing the title and time. macOS delivered its discreet notification while the fixture was closed, and marking it done removed the delivered notification. This was verified through Notification Center with provisional permission. Ordinary banner permission was denied for the interactive test bundle. Simulated notification responses exercised routing and stale-action handling. Actual banner presentation and clicks on macOS notification actions are unverified.

## Performance on the reference Mac

Measurements use an Apple M5 MacBook Air with 16 GB and macOS 27.2.1. Both workload runs used 50,000 fictional entries and the same 30-minute WAV made by repeating public speech. Timing a WAV of this length exercises actual decoding for the time it takes the Mac to process it.

| Measurement | Milestone 2 |
| --- | ---: |
| Sealed vault, process start to displayed entries and recorder, five launches | 675 ms median, 614–705 ms |
| Vault unlock and SQLite open within those launches | 436 ms and 1.9 ms median |
| First-time encrypted vault creation, fixture import, migration and display | 2.680 s |
| Standalone FTS5 search on a warm connection, 960 calls | 67 ms p95 |
| Journal search during transcription, including debounce and results in SwiftUI, 25 queries | 170 ms p95 |
| Native text insertion and scrolling in the journal under load | 0.97 ms and 0.43 ms p95 |
| Typed save through closing Quick Capture under load | 103 ms |
| SwiftUI main-actor wake delay under load | 48 ms p95, 120 ms max |
| Completion of 30-minute recording in journal app | 16.8 s |
| Journal app CPU over the first 16 seconds after this workload | 2.52% of one core |
| Separate native control fixture, peak app and helper footprint / RSS | 720 MiB / 809 MiB |
| Same fixture, sampled process energy, app / helper | 4.47 J / 34.58 J |
| Same fixture, idle app CPU over 15.9 seconds | 0.033% of one core |

The initial Milestone 2 sealed launch measured 1.306 s median. SQLite's query planner used the timeline index for the audio-only expiry check, which could visit thousands of written notes and hold the shared store lock. The migration gives expiry an index restricted to rows with audio. Vault opening starts before the journal window appears, and the background speech-job claim and reminder read can wait for the store off the main thread. The final five timings used an existing sealed vault with the OS filesystem cache available. The first import timing includes 642 ms opening/migrating the store and is a separate case.

During the AppKit fixture’s 86 process samples the helper and host exposed zero observed internet sockets. Energy and physical footprint came from this fixture using the production storage and speech engine. SwiftUI interaction and early idle CPU came from the separately identified instrumented journal app.

## Reproduce

Run the checks on a Mac with the local speech assets installed and an active user session.

```sh
Tests/Storage/run.sh check
Tests/ReviewAnalysis/run.sh --measure
Tests/Reminders/run.sh
Tests/Reminders/run.sh --delivery-quiet
scripts/verify-app.sh review
scripts/verify-app.sh reviewPictures
scripts/verify-app.sh launch
scripts/verify-app.sh load
Tests/Performance/run.sh run 1800
```
