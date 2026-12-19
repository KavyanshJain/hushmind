# Hushmind Lab 3.2B.1 · Automatic journaling

Experimental macOS build **0.3.2 (8)** on `codex/memory-lab-3-2a`, based on `dbcd724`. [Product direction](roadmap.md) · [Implementation](review-analysis.md) · [Consent repair](consent-3.2b.1.md) · [Code map](CODEBASE_MAP.md)

## Build and scope

Launch `/Users/kavya/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app`. The original family output directory is intentional. `scripts/build.sh` produced the arm64 Lab executable under `app.hushmind.lab`. Deep strict ad-hoc signature verification passed, including the speech helper. The bundled model matched the existing local file. The QA directory flag was absent from the release executable. The released Lab vault was not opened for testing. Build 7 was retained locally in `.build/b1/prior`. Never open a migrated v7 vault with older software. The stable checkout remained at `4a46362` with unchanged executable digest.

## What changed

Save writing or finish recording and leave. New text and completed transcripts queue local rules. Capture does not wait for organisation, task extraction or emotion detection. The journal preserves written layout and gives voice entries conservative punctuation, filler cleanup and paragraph breaks where supported. Entry Actions opens the original, any legacy saved organisation and per-entry exclusion. Edits take precedence. Ordinary search covers stored originals and current text.

Clear commitments and appointments go to Tasks. An appointment can have a time without an alert. A deadline can have a day without a guessed hour. Only an explicit, unambiguous future reminder can request automatic scheduling with existing permission. Manual tasks, titles, scheduling, snooze, completion, removal and source links remain available. Marking a narrated activity complete records a count on that entry without closing a task elsewhere.

Moodlets includes inferred observations immediately. The pencil lets the writer correct, confirm or remove them. Manual logs, earlier confirmations, attributed quotes and missing days keep their meaning. No compulsory review or organisation settings were added.

Long-term memory stays manual. The development sidebar remains until 3.5. No chatbot, automatic personal memory extraction, encouragement, cloud integration, new model or model selection is included. Earlier retrieval experiments and negative results remain available.

## Native windows

Captured from the separately identified macOS QA application with fictional data. Each link opens a window capture.

| Surface | Warm light | Graphite |
| --- | --- | --- |
| Journal | [Light](screenshots/3.2b.1/journal-light.jpg) | [Dark](screenshots/3.2b.1/journal-dark.jpg) |
| Tasks | [Light](screenshots/3.2b.1/tasks-light.jpg) | [Dark](screenshots/3.2b.1/tasks-dark.jpg) |
| Moodlets | [Light](screenshots/3.2b.1/moodlets-light.jpg) | [Dark](screenshots/3.2b.1/moodlets-dark.jpg) |

## Privacy and review

Schema 7 removes the old broad history grant because v6 cannot prove when it was authorised. It preserves live epochs and manual selections. Entries saved during a pause or while disabled stay unavailable to future automatic learning after resume, even if history was enabled. A later deliberate history grant covers entries already saved. If the switch remains on, turn it off and back on to reauthorise. This applies across stale tickets, delayed speech and remounts. A manual edit with inactive or stale permission also protects the changed entry. Search is independent. Suppression is conservative and can still miss fresh paraphrases.

The independent Astra High source review identified paused edits, competing schedules, withdrawn and interrogative requests, title collisions, invisible old suggestions blocking corrections, delayed alert invalidation and privacy actions discarding a draft. The implementation now guards those paths. Tests cover ambiguous times, inline withdrawal, source changes, user decisions, dismissal and grant renewal. This was a code review, separate from the native checks.

The [Keychain probe](../Tests/EntryUnderstanding/keychain.sh) used one new fictional encrypted volume, unchanged path, QA identifier and service, interaction disabled and two ad-hoc designated requirements. A created and sealed the volume, A reopened it, B returned OSStatus −25293 before mounting, and A reopened and verified its marker again. Changed signing identity reproduced an authentication failure while preserving the same key and volume. This supports a signing/access issue without proving the cause of every earlier failure. No ACL, encryption or fallback was weakened. A different build may need renewed macOS authorisation. Retain the prior signed build and matching key, use fresh suites for QA and establish a consistent signing identity before personal beta.

## Verification boundaries

**Native QA.** The optimized app used `app.hushmind.lab.qa`, an independent vault and preferences, its own notification namespace and no global shortcut. The `automatic` phase deliberately suspended the first drain, saved writing and a synthetic recording, restarted, ran the bundled speech recognizer, then reopened again. Each replay showed one voice task with alert intent and one inferred voice feeling. The written reminder remained unique. Alert intent is a database result. Physical input separately passed record, pause, resume, audio-only save and deletion in the `microphone` phase. It was never transcribed. The `retry` pair exercised failure, recovery, search, edits and audio expiry.

The `reviewPictures` workflow drives actual controls for keyboard entry, Quick Capture, appointment creation without a sheet, Moodlet confirmation and removal, source navigation, rescheduling UI, completion and manual task creation. The `moods` and `moodPictures` phases covered a populated upgrade, sealed reopen, legacy edits, manual logs, source links, date navigation, history pages, charts and accessibility-tree checks. The `memory` pair checked management and isolation. A dashboard accessibility read initially missed the rendered count. Deeper traversal and waiting for the expected value passed. Detached sheet animation affected early screenshots. The final captures omit detached windows. Synthetic mouse input on a rapidly reopened Moodlet editor was intermittent. Waiting for key status alone was unreliable. The editor now resets transient state, and final checks invoked the actual Save and Remove buttons via the app’s accessibility tree, then checked the visible and persisted results. Both ordinary and injected reduced-motion and reduced-transparency runs passed. Rapid repeated pointer input still merits a manual check.

**Store and simulated checks.** Storage, Moods, Reminders, MemoryIntegrity, automatic rule checks, the visual fixture build and EntryUnderstanding checks passed. The integrity suite compiled pinned v4, v5 and v6 fixtures, reproduced the previous leak, denied migration completion and killed a writer before recovery. Store tests exercised stale results, exclusion and re-entry, retry, original and edited search, FTS rebuilding, duplicate replay, correction, completion, cancellation and deletion. The independent `Tests/Reminders/run.sh --delivery-quiet` app registered a repeating request and updated task, verified real macOS delivery after exit and removed the delivered item on completion. Visible banners and clicking notification actions, live VoiceOver, exhaustive keyboard-only navigation, measured contrast and full reduced-effects coverage remain unverified. Notification doubles tested denied permission, retries, action routing and separation of a silent appointment from an explicit request. Standalone voice-store tests inject transcript text. They do not measure recognition.

## Independent rule comparison

An independent fixture author wrote 44 fictional histories without reading implementation. Development has 14 histories and 16 entries. The sealed split has 30 histories and 33 entries. Related entries stay together. The analyzer was frozen before scoring. Reference time is Monday 7 December 2026 at 09:00 in Asia/Kolkata. The evaluator supplies text, capture type and clock only. Old reminder candidates are treated as proposed tasks. The earlier workflow produced no automatic alerts. The table compares raw analyzer outputs before persistence.

| Held-out measure | Earlier review rules | Automatic rules |
| --- | ---: | ---: |
| Task precision | 3/3 | 6/8 (75%) |
| Task recall | 3/19 | 6/19 (31.6%) |
| Exact supported dates among all dated tasks | 2/13 | 3/13 |
| Correct automatic alert requests | 0/3 | 2/3 |
| False automatic alert requests | 0 | 0 |
| Mood precision | 9/10 | 13/14 (92.9%) |
| Mood recall | 9/22 | 13/22 (59.1%) |
| Entire mood set matched | 21/33 | 24/33 |
| Explicit completion hits | 0/3 | 0/3 |
| Exact reference reading | 2/33 | 30/33 |
| Exact voice reading | 0/3 | 0/3 |
| Entries with added word tokens | 0/33 | 0/33 |
| Content word order retained, ignoring three fillers | 33/33 | 33/33 |

All 30 written entries retained their formatting. The high reading match comes entirely from that preservation. The three dictated readings did not match the reference. Exact matches and token counts are proxies. Human readability and meaning assessment remain open. Dates require a matched task and exact local date or minute. The scorer matches task fragments once and compares case-folded mood sets. Changes across a history are scored entry by entry. Persistence and user decisions have separate integration checks. The small number of speech and reminder examples limits confidence. Zero observed false alerts cannot establish safety. Historical synthetic Hinglish recognition failures remain unresolved.

[Development counts](benchmarks/3.2b.1/development.json) · [Sealed counts](benchmarks/3.2b.1/heldout.json) · [Scoring](../Tests/EntryUnderstanding/score.py) · [Past research](memory-research.md)

## Performance on Apple M5 MacBook Air, 16 GB

Sequential runs with fictional journals. [Recorded aggregates](benchmarks/3.2b.1/performance.json)

| Target | Observation | Result |
| --- | --- | --- |
| Regular launch below 1 s | Five reopens, 584.6–662.2 ms, median 630.7 ms through rows and recorder | Pass |
| Search p95 below 200 ms at 50,000 entries | 76.588 ms across 25 interactions including debounce during transcription | Pass |
| Moodlets below 300 ms | 94.53 ms at 50,000 entries | Pass |
| Month navigation p95 below 100 ms | 38.89 ms across 48 moves | Pass |

Fresh creation and upgrade took 1,931.8 ms. That exceeds one second and is separate from regular launch. In the native load run, 30 minutes of repeated public speech transcribed in 15.921 seconds. Fixture copy and voice save took 620.512 ms. Typed save to panel close took 132.901 ms. Typed insertion p95 was 0.618 ms and scrolling p95 was 0.450 ms. Main-thread wake delay reached 116.761 ms maximum. Idle and settled CPU measured 0.193% and 0.137% of one core. Filtered searches passed again after reopen.

A separate 250-entry optimized store probe measured p95 save 1.369 ms, read plus analysis 0.410 ms and derived commit 1.623 ms. Total CPU was 302.18 ms and final resident memory was 11.91 MiB for this standalone process. The sampled native QA process reached 152.16 MiB during functional testing. Sampling excluded the recognizer child and is not a peak bound for transcription.

**Contention remains.** At 100,000 entries and 100,000 memories a single ordinary save took 2.10 ms. Starting a save 20 ms into a 3,909 ms reset delayed it to 3,886 ms. Both the saved text and pending work survived. The single writer holds the lock while cascading evidence, version and FTS removals. This comparison isolates contention but does not apportion time among those operations. Keep reset atomic. Profile the delete path before changing storage architecture.

## Reproduce

Run these in the Lab worktree with existing local assets. Run each measurement separately. Keep the sealed scoring command for a frozen candidate.

```sh
Tests/MemoryIntegrity/run.sh
Tests/Storage/run.sh
Tests/Moods/run.sh
Tests/ReviewAnalysis/run.sh --automatic
Tests/Reminders/run.sh
Tests/EntryUnderstanding/keychain.sh
Tests/EntryUnderstanding/run.sh check
Tests/EntryUnderstanding/run.sh development
Tests/EntryUnderstanding/run.sh heldout
Tests/EntryUnderstanding/run.sh measure
scripts/verify-app.sh automatic
scripts/verify-app.sh reviewPictures
HUSHMIND_VISUAL_MODE=accessibility HUSHMIND_QA_CONTROLS_ONLY=1 scripts/verify-app.sh reviewPictures
scripts/verify-app.sh moods
scripts/verify-app.sh moodPictures
scripts/verify-app.sh memory
scripts/verify-app.sh retry
scripts/verify-app.sh launch
scripts/verify-app.sh moodLoad
scripts/verify-app.sh load
scripts/build.sh
```

The separate microphone phase takes real input for two seconds. Use it only when the room is suitable for a disposable local test.

## Next evaluation

For 3.2B.2, compare candidates offline against these frozen rules. Add independent dictated histories, human judgments of readability and meaning, corrections, completion language, sarcasm and mixed-language cases. Evaluate false alerts separately from task extraction. Preserve explicit OS action gates and check evidence against the current revision. Measure the model’s load, memory, concurrent speech cost and idle behavior. No candidate is approved by this report.
