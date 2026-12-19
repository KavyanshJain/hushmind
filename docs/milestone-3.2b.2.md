# Hushmind Lab 3.2B.2 · Delivery

**Build 0.3.2 (9) keeps the improved Swift rules.** None of the three language models cleared the safety and usefulness requirements. Granite retrieved more task evidence, but nine of its eleven proposed alerts failed validation against the reference. Even the sparse reading mode offered no improvement on the final split. No GGUF, experimental inference executable, service or model selector is part of the app. The built-in rules work offline, including when all experiment files are inaccessible.

[Results by language and medium](benchmarks/3.2b.2/results.md) · [Methods, pinned sources and reproduction](benchmarks/3.2b.2/protocol.md) · [Blinded packet](benchmarks/3.2b.2/review.md) · [Separate answer key](benchmarks/3.2b.2/key.json) · [Storage](benchmarks/3.2b.2/storage.md)

## What changed in the application

- Save and leave as before. The background queue handles new text and completed transcripts only. Editing, deleting or excluding an entry interrupts the drain. A fresh pass handles outstanding jobs. The transactional token, source revision, content, capture zone and exclusion checks protect against a late result.
- Clear spoken withdrawals, examples, quoted requests, negation, time corrections, repeated requests and mixed clauses receive dedicated handling. A supported revised time preserves the full contiguous evidence. A question, competing time, DST gap or ambiguous local clock cannot supply that replacement time. A reminder can be targeted across an intervening silent task. No model can create tasks or notifications. A pending native task and an actual alert are separate decisions.
- The reading keeps deliberate layout, groups some related clauses, and can break a long unpunctuated passage at a topic change. Use **Entry Actions → Original Wording** or **Original Transcript**, then **Use original in editor**, to stage a restoration. Existing edits stay authoritative. No review queue or organisation mode is required.
- Moodlets shows whether a label was logged, detected in an explicit report, inferred earlier, confirmed or edited. Automatic detection never constitutes confirmation. Calendar, history and charts share the underlying records. Completion recognition can coexist with multiple feelings. Partial progress is evaluation evidence only. No automatic personal memory, cross-task completion, chat or generative reflection was implemented.
- [Schema 8](consent-3.2b.2.md) retains history grants and suppression. On upgrade it checks only untouched future automatic alerts, repairs supported corrections and mutes unsupported alerts. Silent obsolete tasks can remain visible. An old build cannot reopen an upgraded schema. Preserve earlier signed builds and keys. Cross-build keychain access remains dependent on signing identity.

## Selection evidence

The [original 33 entries](benchmarks/3.2b.1/heldout.json) and their results are unchanged. On [replay](benchmarks/3.2b.2/previous-split.json), task precision rose from 6/8 to 9/11 and recall from 6/19 to 9/19. Exact dates rose from 3/13 to 5/13. Correct completions rose from 0/3 to 1/3. Mood results stayed at 13/14 precision and 13/22 recall. Word order survived in 33/33. Exact voice readings stayed at 0/3. **Correct explicit alerts fell from 2/3 to 0/3** because the tighter action-verb gate can silence ordinary requests. No false alert was observed on this replay. Retain this regression. Do not patch verbs to these answers.

The independent corpus has 120 entries, split 24/24/72. The 108-request pilot used the same 12 development items for every candidate and strategy. Here are sparse-edit O2 counts. A task match requires an exact supporting quote, an action anchor and a nonempty title. The separate strict comparison also requires that anchor in the title.

| Model | Syntax | Matched tasks / proposed / expected | Correct moods / proposed / expected | Exact due / expected | Correct / proposed alerts | Process ready | Peak RSS |
|---|---|---|---|---|---|---|---|
| Gemma 4 E2B | 12/12 | 1/18/7 | 6/27/8 | 0/7 | 0/6 | 1.415 s | 3.62 GB |
| Granite 4.1 3B | 12/12 | 0/2/7 | 2/3/8 | 0/7 | 0/1 | 0.849 s | 2.54 GB |
| Gemma 4 E4B | 12/12 | 5/8/7 | 0/6/8 | 0/7 | 0/3 | 1.646 s | 5.00 GB |

E2B produced 40 unsupported alert proposals in O1, and five of twelve rewrites failed in O3. E4B had the strongest O2 task and progress evidence, including 2/2 progress matches, but its three alert proposals were unsupported. Four of eleven usable E4B rewrites showed lexical risk. After the completed pilot, the guard deferred further E4B work on loading. Two initial deferrals lacked separate cause readings. A diagnostic attempt captured memory pressure 2, thermal 1 and unchanged swap. Do not infer a thermal shutdown or retry under pressure. No subsequent E4B inference was forced. There is no extended Gemma score.

Granite was the least costly pilot process and produced valid syntax across the pilot, frequently returning empty lists. Three format examples in O2x improved task yield. On validation Granite O2x found 6/8 tasks with seven proposals, but no exact date among seven dated tasks. Its O3 rewrite control moved five of 24 closer to a reference, four farther away and flagged four for critical lexical changes. The [24 shuffled examples](benchmarks/3.2b.2/review.md) compare the improved native reading with these two Granite configurations. No human ratings or model-judge ratings are claimed.

### Untouched 72-entry evaluation

| Measure | Build 8 rules | Build 9 rules | Granite O2x alone |
|---|---|---|---|
| Task precision | 9/10 | 9/9 | 19/29 |
| Task recall | 9/32 | 9/32 | 19/32 |
| Correct dates | 1/23 | 1/23 | 5/23 |
| Correct / proposed / expected alerts | 0/1/6 | 0/0/6 | 2/11/6 |
| Correct / proposed / expected feelings | 0/0/23 | 0/0/23 | 0/0/23 |
| Correct / proposed / expected completions | 0/1/9 | 1/2/9 | 1/1/9 |
| Progress matches | 0/9 | 0/9 | 0/9 |
| Exact evidence references | 11/11 | 11/11 | 25/30 |

Native task precision was 100% with a 95% Wilson interval of 70.1–100%. Recall was 28.1% (15.6–45.4%). Granite reached 65.5% precision (47.3–80.1%) and 59.4% recall (42.3–74.5%). Requiring the anchor in Granite's title reduced 19 matches to nine. A valid quote alone is inadequate. In 46 English entries native matched 9/23 tasks with nine proposals. Granite matched 12/23 with 21 proposals. In 26 Romanized Hinglish entries native matched 0/9 and Granite 7/9 with eight proposals, falling to zero under the title check. Neither found a correct Hinglish date. Both missed all explicit moods on this split. Precision with zero predictions is undefined.

Granite returned valid structures for 72/72 and left every reading identical. Native left all 18 clean and ten messy written items unchanged. It changed 12/38 short and 2/6 long voice entries. Thirteen moved closer to a reference and one farther. Word order and wording were unchanged apart from punctuation, case, whitespace and allowed fillers on 72/72. One lost a filler. There were no flagged critical lexical changes in either final reading, which does not prove semantic or emotional fidelity. The guarded Swift replay changed no native readings after 72 model calls. Selective replay used 44 calls for the same outcome. Both kept extraction native. More passes or expansion to 600–1,000 entries would not resolve these observed failures.

Safety and provenance gates precede the proposed weighting. No candidate qualified for a weighted score. The 99% meaning and 99.5% syntax population objectives remain unproven. Native recall, completion precision and recall missed targets. The zero-alert result lacks useful coverage. There is no basis to claim 95% emotion precision. Keep task and mood editing available. Do not rely on automatic detection for a critical reminder.

## Verification on the M5 MacBook Air, 16 GB

**Actual app.** [QA measurements](benchmarks/3.2b.2/native.json) came from a separate optimized app.hushmind.lab.qa and fictional encrypted vaults. Typed capture with a revised reminder and synthesized voice through real Whisper survived pending processing and two reopens. Each yielded one linked task with alert intent. Invalid speech input configuration, retry, search, edit preservation and independent retention passed. Journal, Quick Capture, Tasks, Moodlet editing and removal, source navigation and memory isolation passed. QA also opened and found the 50,000th fixture under denial of access to all experimental assets. A separate signed notification check observed quiet macOS delivery while closed and removal after completion. This does not demonstrate clicking actions or seeing a banner.

| Interaction | Measured | Goal |
|---|---|---|
| Five regular launches through journal rows and recorder | 605.3–678.4 ms, median 653.4 ms | <1 s |
| Fresh vault and upgrade | 1,957.4 ms | Separate from regular launch |
| Search during transcription, 50k entries, n=25 including debounce | 75.299 ms p95 | <200 ms |
| Moodlets, 4,080 observations | 72.13 ms | <300 ms |
| Calendar, 48 moves | 42.02 ms p95 | <100 ms |
| Granite warm short, n=65 | 2.337 s p95 | ≤5 s |
| [Granite warm medium](benchmarks/3.2b.2/medium.json), n=20, concatenated timing inputs | 3.334 s p95 | ≤10 s |

Thirty minutes of repeated public speech took 16.137 s. Voice save including fixture copy took 582.476 ms. Typed save through panel closing took 88.026 ms. Insertion and scrolling p95 were 0.938 and 0.504 ms. Main-thread wake delay peaked at 34.354 ms. Idle and settled CPU were 0.527% and 0.445% of one core. The model experiments ran separately from transcription.

**Store and simulations.** The [250-save probe](benchmarks/3.2b.2/reset.txt) measured p95 1.143 ms save, 0.359 ms read plus analysis and 1.536 ms commit with independent revalidation. Final standalone RSS was 12.61 MiB. At 100k entries and 100k memories, a normal save took 1.84 ms. During atomic reset it took 3,973 ms. Deleting memory records including cascades occupied 3,785 of 3,997 ms. Keep deletion atomic. The probe does not isolate individual cascades.

The SQLite preservation run kept 120/120 originals and manual readings byte-exact across replay, audio expiry, FTS rebuild and reopen, with 72 scripted transcript injections. Storage, ReviewAnalysis, EntryUnderstanding, Moods, Reminders and MemoryIntegrity checks passed. Populated v4–v7 tests covered rollback and writer death, permissions, delayed captures, suppression, forged outputs and correction authority. Notification denial and actions used doubles. Stale edit and cancellation checks are deterministic component tests. The independent read-only review identified negated revisions, questions, duplicate replacements, intervening tasks, a rearmed declined v7 slot and harness issues. Regression checks and the follow-up review cleared those findings.

**Speech.** [Six synthesized clips](benchmarks/3.2b.2/wer.json) used Samantha and the existing network-denied Whisper base. Word errors were 6/95 in English and 40/48 in Romanized Hinglish. The English voice is a poor proxy for natural bilingual speakers. Granite dropped from one correct task and one completion on scripts to zero of both on recognized text. Native retained one of each. These are development diagnostics with repeated inputs.

**Privacy and lifecycle.** The worker used fictional text only. Network and protected-canary checks passed. The log screen found zero exact fixture strings in 60 files. It cannot exclude fragments, system diagnostics or every possible leak. Initial Metal initialization failed under the first filesystem policy. The [documented exceptions](benchmarks/3.2b.2/protocol.md) allow runtime access without opening journal storage. Malformed JSON exposed a teardown abort. Scoped resource ownership fixed it. The recovery probe observed a clean error, cancellation without output in 22.7 ms and successful subsequent loads. Retained fingerprints cover both worker versions for unchanged predictions. No journal has been used as a probe.

Granite process-ready p95 was 761 ms across six lifecycle starts with ordinary file caching. Final first token p95 was 651 ms, with 877 prompt and 36.9 generated tokens/s. The 72-request process peaked at 2.62 GB RSS and 497 MB kernel physical footprint. Holding the model for 15, 30 or 60 seconds retained about 2.60 GB RSS versus about 146 MB after freeing it before exit. Prefer immediate release if a future worker is justified. One process per candidate in the pilot used 197.1 / 22.3 / 87.3 CPU seconds for E2B / Granite / E4B. Corresponding OS energy estimates were 1,225 / 116 / 516 J. Token counts and output failures differ. Battery moved from 65% to 56% over the pilot and reached 49% at the later medium check. Completed pilot endpoints reported no thermal warning, pressure 1 and swap used 231 MB. Endpoint samples miss transients. No GPU utilization percentage, full unified-memory attribution, direct wattmeter or model-only battery measurement was available. See [resource tables](benchmarks/3.2b.2/results.md).

## Visual and build evidence

| Screen | Light | Dark |
|---|---|---|
| Journal | [Light](screenshots/3.2b.2/journal-light.png) | [Dark](screenshots/3.2b.2/journal-dark.png) |
| Tasks | [Light](screenshots/3.2b.2/tasks-light.png) | [Dark](screenshots/3.2b.2/tasks-dark.png) |
| Moodlets | [Light](screenshots/3.2b.2/moodlets-light.png) | [Dark](screenshots/3.2b.2/moodlets-dark.png) |

Actual QA controls and injected reduced effects passed. Live microphone, VoiceOver, end-to-end keyboard-only use, measured contrast and notification buttons remain unverified. The iOS simulator version warning did not block macOS builds. No personal vault was opened to check cross-build access.

The cumulative scripts/build.sh product is **.build/Experiments/3.2A/Hushmind Lab.app**, app.hushmind.lab, arm64, ad-hoc signature CDHash dbd43ff42d8a9e775dde9cb97e08d110653d72ca. Strict deep verification passed for builds 7, 8 and 9. The bundled speech assets matched local files. No GGUF, hm-infer or linked llama library was present. The stable executable hash stayed unchanged. The signed Lab app itself was verified on disk. Only independent QA identities ran against test vaults.

**Next decision.** Address missed explicit reminders and emotions on new independent development cases, evaluate real bilingual speech with consent and collect blinded human judgments. Require useful precision and recall together before considering any personal intelligence extension. The next planned milestone remains 3.3. It has not begun.
