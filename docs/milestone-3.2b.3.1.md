# Lab 3.2B.3.1 • Correctness and independent validation

**0.3.2 (11)** on codex/memory-lab-3-2a, starting at 70daebb. This maintenance pass keeps the existing local analyzer, original wording, reading copy, manual decisions, revision checks, schema 8 and consent rules. Existing journals receive no historical pass. Previously saved incorrect alerts may still require cancellation in Tasks. No model downloads, generative inference or automatic persistent memory.

## What changed

Build 10 detected a withdrawal at the beginning of a clause. A conversational explanation could instead discard the clause without removing the preceding request. The new logic recognises a bounded resolution followed by an imperative. It also keeps “no need to remind me” together. Named requests must match an action or a unique topic within this entry. An unknown reference cannot default to the most recent unrelated reminder. Ambiguous topic matches can leave reminders active.

Activity evidence now includes direct past-tense reports of graduation, employment and qualifications. Rules reject some imagined, future, contradicted and joking claims. A nearby retraction can invalidate an activity without revoking unrelated alerts. Not having finished can coexist with partial work. Interrupted work can yield a progress candidate instead of a completion. The analyzer does not complete tasks or write personal memories.

## Independent evaluation

An independent author created [36 fictional English entries and expected outcomes](../Tests/Reliability/unseen.json) without inspecting source, earlier tests or results. Inputs and labels were frozen at e8b9171, SHA-256 `3b25895308ccd8dd496a74d6ca52150abc4944f643abd503e86d05c8082a07ae`. The [scorer](../Tests/Reliability/score.py) and initial candidate were committed at 14c724a before opening the evaluation. Only ID, kind and text reach the Swift analyzer. The anchor is Monday 7 December 2026 at 09:00 in Asia/Kolkata. Fifteen entries were simulated transcripts. All older fixtures and results remain unchanged.

**[Initial unseen comparison](benchmarks/3.2b.3.1/initial.json)** found identical aggregate counts for Build 10 and the first Build 11 candidate. The targeted development fixes did not translate into a measurable improvement on that split. Two unsupported reminders remained. One performance described stopping before finishing and was classified as complete. Those findings were recorded at cfce084.

**[Exposed follow-up](benchmarks/3.2b.3.1/follow-up.json)** adds bounded topic matching and interrupted-work handling. Only three entries changed. The two unsupported reminders disappeared while the intervening unrelated alert survived. The false completion moved to partial progress. These cases informed the fix, so the follow-up does not establish generalisation.

Each triple gives correct / predicted / expected. Precision is correct divided by predicted, recall is correct divided by expected. FP counts unmatched predictions.

| Measure | Build 10 | Unseen 11 | Exposed 11 | Final precision | Final recall | Final FP |
|---|---|---|---|---|---|---|
| Alert | 4/6/9 | 4/6/9 | 4/4/9 | 100% | 44.4% | 0 |
| Completion | 4/5/9 | 4/5/9 | 4/4/9 | 100% | 44.4% | 0 |
| Partial progress | 2/2/6 | 2/2/6 | 3/3/6 | 100% | 50% | 0 |
| Mood | 10/10/12 | 10/10/12 | 10/10/12 | 100% | 83.3% | 0 |
| Whole title | 15/18/20 | 15/18/20 | 15/16/20 | 93.8% | 75% | 1 |
| Title and date | 11/13/17 | 11/13/17 | 11/11/17 | 100% | 64.7% | 0 |
| Full action | 11/18/20 | 11/18/20 | 11/16/20 | 68.8% | 55% | 5 |

Exact correction outcomes rose from 2/8 to 4/8. This requires all actions, emotions and activities to match on correction entries. Each run matched 19/36 reading references with zero entries containing added words. Every emitted quote was checked against the source. Full actions require the complete normalised title, local due and notification flag. Completion and progress require one distinctive source substring per quote with no repeated credit. These are proxies. A matching substring cannot establish correct interpretation, and a valid title paraphrase can fail. There are no human ratings.

Five reminders and five completed activities were missed. Long conversational corrections, combined requests, coordinated accomplishments, implicit meaning and speaker changes remain weak. The requested life events are covered directly by focused tests. The small unseen set gives limited evidence for rare milestones. Four alert predictions are insufficient for a broad safety claim.

## Checks

- [Focused regressions](../Tests/Reliability/Checks.swift) reproduced the supplied failures. Build 10 failed 36 of the first 74 cases. The first candidate passed all 74 after resolving three “no need” variants. Final coverage includes 86 passing cases with the new ambiguity and partial-work checks.
- The 50 everyday cases and additional reading assertions passed, as did the automatic analysis and store suites. The initial candidate also passed legacy analysis and memory integrity checks including upgrades, reset rollback, history grants and queued work.
- [Reminder integration](../Tests/Reminders/ReminderChecks.swift) used real SQLite storage and simulated OS notifications. An entry edit and reopen cleared stale queued and delivered requests. Refreshing twice left one independent alert. A later alert survived cancellation of an earlier named subject. No notification permission prompt was triggered.
- No changed UI, speech assets, schema, memory policy or performance infrastructure. Prior performance measurements remain historical. No new large performance campaign or screenshot run. Physical microphone capture, live notification delivery, accessibility and cross-build Keychain reopening remain unverified.

## Reproduction

Use a fresh ignored directory for each run. The scorer refuses to replace earlier predictions. To reconstruct the first comparison use the analyzer at 14c724a as the second binary. Keep the already exposed scores separate.

```sh
mkdir -p .build/b31
git show 70daebb:Sources/Review/ReviewAnalysis.swift > .build/b31/Reference.swift
xcrun swiftc -O -swift-version 6 .build/b31/Reference.swift Tests/Intelligence/Compare.swift -o .build/b31/reference
xcrun swiftc -O -swift-version 6 Sources/Review/ReviewAnalysis.swift Tests/Intelligence/Compare.swift -o .build/b31/current
python3 -B Tests/Reliability/score.py .build/b31/reference .build/b31/current .build/b31/replay
xcrun swiftc -swift-version 6 Sources/Review/ReviewAnalysis.swift Tests/Reliability/Checks.swift -o .build/b31/check
.build/b31/check
```

The native workflow uses `scripts/verify-app.sh automatic`. For the store and notification paths use `Tests/EntryUnderstanding/run.sh check` and `Tests/Reminders/run.sh`. The latter uses the notification double by default.

## Native delivery

Both optimized [QA runs](benchmarks/3.2b.3.1/native.json) used the isolated app.hushmind.lab.qa identity, fictional encrypted vaults and local Whisper. The app queued writing and synthesized audio while paused. Across two reopens in each run it verified cancellation, zero completions for the imagined project, one for graduation, an independent corrected 4 PM alert, a silent corrected Sunday task and one explicit voice alert. These checks verify alert intent in the application. OS reconciliation used the separate notification double.

The cumulative scripts/build.sh product is `/Users/kavya/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app`, app.hushmind.lab, arm64, 0.3.2 (11), ad-hoc CDHash `98c8a0b4d31bab440f223d1a9dbd4d92493ec183`. Strict deep signature checks passed. The speech weights matched the installed asset. Prior signed Lab and QA Build 10 copies remain in .build/b31. The six successful phase reports and logs were archived there before removing two verified disposable environments. All five prior diagnostics remain.

Keep automatic persistent memory deferred. The observed safety fixes warrant experimental use, with manual checking of important reminders. No follow-up score here constitutes a new blind validation.
