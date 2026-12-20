# Hushmind Lab 3.2B.3 • Everyday journal understanding

**Experimental 0.3.2 (10)** on `codex/memory-lab-3-2a`. Use [the original and organised examples](benchmarks/3.2b.3/examples.md) to judge the wording. The six requested scenarios now pass as writing and unpunctuated speech. Independent recall remains too low to use these signals for automatic personal memory.

## Everyday changes

Save writing or finish dictation and leave. The existing background worker processes new and changed entries. Originals and edited readings keep their separate roles. No new setting, model, compulsory review or historical pass. Manual task and Moodlet decisions retain precedence. Only exact source spans can support a result. The store rechecks source revision, exclusion and native output before committing. Schema 8 remains unchanged.

- Reading uses bounded sentence and clause cues, first-person transitions, speech-edge filler removal, capitalisation, and paragraph breaks at topic changes or shifts to plans. A simple word-overlap check can break longer paragraphs. The reading copy cannot authorise actions. Lists, layouts and quotations receive conservative treatment.
- Tasks can share a leading day or carry individual deadlines. A restated object with an explicit contrast can inherit a silent day across a correction. Appointment prefixes and certain trailing asides can be removed. Month dates, spoken quarter and half hours, and constrained times of day supplement existing relative dates. Only a direct, supported future reminder request can alert. Unclear revisions cancel alert eligibility. Manual creation remains important.
- Moodlets can recognise joined feelings across a short qualifying phrase and affirmative contrasts after negation. Detected reports retain provenance. An inferred label never amounts to user confirmation.
- Partial work, practice, learning, decisions and returning to an activity can produce transient evidence. Only completion counts persist as activity metadata. No automatic task completion, personal memory writing, conversation or encouragement notifications.

The shared Swift [analyzer](../Sources/Review/ReviewAnalysis.swift) uses Foundation behind EntryAnalyzing. The benefit is predictable execution and an explicit separation between prose and scheduling. Apple's Natural Language framework was considered but left out. This milestone needed behaviour on unpunctuated and mixed-language input with no platform-specific contract. No comparative speed or quality claim is made for that framework. The current Whisper path returns plain text via `-otxt -of -`. It exposes no existing pause intervals to the analyzer. Exporting and aligning timed segments would change the speech pipeline. First test incremental value on paired fictional audio before adding it. For difficult run-ons consider a small local boundary tagger, evaluated on negation, names, uncertainty and pauses, with zero authority over tasks.

## Quality and limitations

The [30 independent fictional entries](../Tests/Everyday/fresh.json) were separately authored. They include 25 English and five Romanized Hinglish entries, 15 voice transcripts and seven corrections. No audio recognition is measured here. At 09:00 on 7 December 2026 in Asia/Kolkata the same native harness received only ID, kind and source text. [Initial results](benchmarks/3.2b.3/fresh.json) compare d3db5be with c773869. **[Follow-up results](benchmarks/3.2b.3/follow-up.json) use exposed cases.** Misses informed subsequent rules. These gains need independent replication.

Each triple is **correct / predicted / expected**. Precision divides by predictions and recall divides by expected. Zero predictions give undefined precision. FP counts unmatched predictions. For titles the whole case-folded word sequence must match, with punctuation ignored. Dates also require the matching title. Alerts additionally require the exact requested date and time. Full actions include the alert decision. One-to-one activity matches use exact source quotes with an annotated action substring. These are lexical proxies, with no human rating.

| Measure | Build 9 | Initial 10 | Follow-up 10 | Final precision | Final recall | Final FP |
|---|---|---|---|---|---|---|
| Complete title | 3/7/27 | 3/8/27 | 10/13/27 | 76.9% | 37.0% | 3 |
| Full action | 2/7/27 | 2/8/27 | 8/13/27 | 61.5% | 29.6% | 5 |
| Title and date | 1/3/21 | 1/3/21 | 6/9/21 | 66.7% | 28.6% | 3 |
| Reminder | 0/0/7 | 0/0/7 | 2/2/7 | 100% | 28.6% | 0 |
| Mood label | 6/6/14 | 7/7/14 | 9/9/14 | 100% | 64.3% | 0 |
| Completed activity | 2/2/6 | 3/3/6 | 3/3/6 | 100% | 50% | 0 |
| Progress | 0/0/5 | 0/0/5 | 3/3/5 | 100% | 60% | 0 |
| Internal reading boundary | 39/39/72 | 39/39/72 | 41/41/72 | 100% | 56.9% | 0 |

Initial title precision fell from 42.9% to 37.5%. Some references need paraphrasing or resolving a pronoun. The final output still includes one narrative tail, one literal appointment label and one unresolved recipient. Exact action and mood sets on correction cases remained **2/7** for all three. The follow-up handles shared days, short purpose clauses, explicit same-day periods, clearer second requests after opt-out and coordinated self-reports. It still misses indirect reminders, distant references to a day, intervening reported speech and long self-corrections. No unsupported alerts were observed, with very few positive predictions. This cannot establish safety on arbitrary journals.

English follow-up hits were 10/23 titles, 6/18 dates, 2/6 reminders, 9/11 moods, 3/4 completions and 3/4 progress. None of the five Hinglish examples yielded extractions in any run. Coverage is still limited to English patterns.

**Reading was scored separately.** Exact match to one acceptable reference was 16/30, 16/30 and 17/30 respectively. Voice exact was 1/15, 1/15 and 2/15. Each run changed eight readings, kept the sole explicit layout, added no words and kept content words in order across 30/30 after ignoring voice fillers. Boundary matches compare internal punctuation breaks or blank lines at aligned word positions. Capitalisation, personality, correct grouping and meaning still need reader judgement.

### Frozen regression sets

- [Build 9 on the earlier 33](benchmarks/3.2b.2/previous-split.json) → [initial](benchmarks/3.2b.3/previous-split.json) → [follow-up](benchmarks/3.2b.3/follow-up-33.json). Task phrase hits 9/11/19 → 13/15/19 → 13/15/19. Dates 5/13 → 7/13 → 7/13. The one unmatched final dated item had the right day but a different determiner in its title. Reminders **0/0/3 → 2/2/3 → 2/2/3**, recovering the two English alerts. Mood labels 13/14/22 → 13/14/22 → 14/15/22. Completions 1/1/3 and readings 30/33 throughout. This older scorer permits partial title matches.
- [Build 9 on the 72](benchmarks/3.2b.2/final.json) → [initial](benchmarks/3.2b.3/initial-72.json) → [follow-up](benchmarks/3.2b.3/follow-up-72.json). Evidence-based task hits 9/9/32 → 10/10/32 → 10/10/32. Dates 1/23 → 2/23 → 3/23. Reminders 0/0/6 → 0/0/6 → 1/1/6. Moods 0/0/23 → 2/2/23 → 2/2/23. Completions stayed 1/2/9. Progress regressed from 0/0/9 to **0/1/9** in both Build 10 runs. Exact readings stayed 18/72. Final readings were closer to a reference for 13 and farther for one. One word was removed, none added. No broad generative comparison was repeated.

## Verification

**Actual macOS application** under the separate app.hushmind.lab.qa identity with fictional encrypted vaults. [Measurements and phase outcomes](benchmarks/3.2b.3/native.json) distinguish the first cycle from newAuto and newControls after the final changes. Paused typed and synthesized speech capture survived the queue and two reopens. The changed clock remained one 4 PM alert, the corrected object one silent Sunday task, and local Whisper produced one linked voice task with alert intent. Journal capture, appointment, source navigation, Moodlet correction and removal passed through native controls. Memory controls and reopen also passed. Two earlier composited-window runs failed during capture at memory.updated and moods.source. Partial images were retained locally. **Full light/dark screenshot and contrast verification is incomplete.** The controls-only runs verify interactions. Physical microphone, live notification delivery and buttons, VoiceOver and a full keyboard-only pass remain unverified.

**Performance on M5 MacBook Air, 16 GB.** Serial measurements on the first Build 10 candidate, retained across subsequent rule edits. Launch, search, calendar and reset paths were unchanged. The final binary received workflow and signature checks without repeating these large loads.

| Check | Observation | Goal |
|---|---|---|
| Five regular launches through rows and recorder | 599.5–698.3 ms, median 634.4 ms | <1 s |
| New vault and upgrade | 1,870 ms | Separate from regular launch |
| Search during transcription, 50k entries, 25 searches including debounce | 74.003 ms p95 | <200 ms |
| Moodlets with 4,080 observations | 76.04 ms | <300 ms |
| 48 calendar moves | 43.19 ms p95 | <100 ms |

The repeated 30-minute public audio fixture finished in 16.122 s. Panel close after typed save took 140.021 ms and voice save with copy 674.854 ms, slower than Build 9's 88.026 and 582.476 ms in single runs. Insertion and native scrolling p95 were 0.701 and 0.428 ms. Main wake delay peaked at 56.550 ms. Idle and settled CPU were 0.200% and 0.126% of one core.

**Store and simulated tests.** The [250-save probe](benchmarks/3.2b.3/reset.txt) measured save/read plus analysis/commit p95 of 0.897/0.438/1.491 ms with 14.59 MiB final standalone RSS. App peak memory was not measured. [Build 9](benchmarks/3.2b.2/reset.txt) measured 1.143/0.359/1.536 ms and 12.61 MiB. At 100k entries and memories, [atomic FTS clearing](memory-architecture.md) reduced reset time from 3,997 to 1,044 ms and concurrent save wait from 3,973 to 1,021 ms. Record cascades still took 982 ms. A save can still block for about a second. Rollback after index removal, search integrity, post-reset deletion, migrations, permission transitions, source revisions, manual corrections, exclusions, replay, storage and Moodlets passed. The reminder harness used simulated notifications.

Final rules passed the automatic and legacy suite, 50 focused cases and two additional reading assertions, and entry-store checks. The legacy review harness measured short and long p95 of 0.095 and 6.695 ms. Those timings do not measure the full automatic queue.

## Build, storage and handoff

Launch `/Users/kavya/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app`. The cumulative scripts/build.sh product is app.hushmind.lab, arm64, ad-hoc CDHash `07f8740d4c97a418d1a61093d010a0d0a685fa23`. Strict deep verification passed. The bundled Whisper model matched the installed copy. No GGUF or language-model worker was bundled. Stable main stayed at 4a46362, with identical stable executable SHA-256. As with prior ad-hoc builds, retain the matching signed app for old Lab vaults. Cross-build keychain access remains unverified.

The app occupies 161,052 KiB, up 88 KiB relative to the Build 9 copy. The ignored .build tree grew by about 851 MiB overall, including both signed Build 9 copies and two new failed diagnostic environments. Local assets remained at 11,259,468 KiB. Archived and verified 19 phase reports plus logs under .build/b3/evidence before removing the eight detached successful QA fixtures. The three previous diagnostics, two new capture failures and earlier archive remain. No model downloads or deletions.

**Recommendation.** Hold automatic personal memory. A new independent sample should test correction scope, actor attribution, misleading progress and complex spoken timing. Keep uncertain signals transient. Low recall and a false progress observation could produce misleading encouragement. No 3.3 work started.

## Reproduction

Keep generated predictions in ignored local storage. Use the pinned Build 9 source, c773869 for the first Build 10 pass and the delivered source for follow-up. Use a separate output directory when replaying to preserve the initial reports.

```sh
mkdir -p .build/b3/replay
git show d3db5be:Sources/Review/ReviewAnalysis.swift > .build/b3/replay/v9.swift
git show c773869:Sources/Review/ReviewAnalysis.swift > .build/b3/replay/initial.swift
for v in v9 initial final; do
  src=".build/b3/replay/$v.swift"
  if [ "$v" = final ]; then src=Sources/Review/ReviewAnalysis.swift; fi
  xcrun swiftc -O -swift-version 6 "$src" Tests/Intelligence/Compare.swift -o ".build/b3/replay/$v"
done
for v in initial final; do
  python3 -B Tests/Everyday/compare.py .build/b3/replay/v9 ".build/b3/replay/$v" > ".build/b3/replay/$v.json"
  ".build/b3/replay/$v" Tests/Intelligence/Corpus/evaluation.json > ".build/b3/replay/$v-72.json"
  python3 -B Tests/Intelligence/score.py Tests/Intelligence/Corpus/evaluation.json ".build/b3/replay/$v-72.json"
done
xcrun swiftc -swift-version 6 Sources/Review/ReviewAnalysis.swift Tests/Everyday/Checks.swift -o .build/b3/replay/checks
.build/b3/replay/checks
```

The 33-entry runner is Tests/EntryUnderstanding/run.sh heldout. Use check for store tests and profile for the contention probe. The native runner is scripts/verify-app.sh with automatic, launch, moodLoad and load separately. Set HUSHMIND_QA_CONTROLS_ONLY=1 for memory and reviewPictures when checking interactions alone. Keep each failed QA run for diagnosis.
