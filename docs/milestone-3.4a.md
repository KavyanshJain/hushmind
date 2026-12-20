# Hushmind Lab 3.4A · Weekly encouragement preview

**0.3.4 (14)** starts at ad09a64. Application code is at b472c7d on codex/memory-lab-3-2a. This is an internal, fictional preview. Unsolicited delivery remains off.

## Trying the preview

In the existing Memory area, choose the calendar button labelled **Weekly preview**. Browse eight fictional histories using Previous, Next or the arrow keys. Done closes the sheet. The sheet uses fixed originals with the existing local extractor and the weekly renderer. It has no vault handle, personal settings or scheduling side effects.

| Fictional history | Rendered result |
| --- | --- |
| Two milestones | You graduated this week and delivered your first paid project. |
| Postponed plan | Silence |
| Resumed activity | You got back to painting after a long break this week. |
| A difficult week | You tried to finish your portfolio. You also fixed the rendering issue. |
| Partial work | A step worth noticing this week — you finished half of the illustrations. |
| Learning | You learned how to tune your guitar this week. |
| Previously shared submission | Silence |
| Retracted accomplishment | Silence |

These are outputs for human review. No human ratings were collected. “No message this week” explains silence inside the preview only.

## Selection, privacy and novelty

The [architecture](memory-architecture.md) defines the week, evidence and transaction boundaries. The selector runs only on demand. It ranks supported milestones and outcomes, learning and returns, partial work and starts. It never asserts that a component completes its parent. Attempts retain their wording and need another supported development. An open report cannot establish present failure or ongoing difficulty. A completed task proves a checkmark only. No titles or task counts enter the selector. Manually entered prose without typed progress cannot qualify on its own.

The isolated simulator needs both explicit opt-in and confirmed evidence. The default quiet interval runs from 21:00 to 09:00 local time. An equal or invalid pair of hours fails closed. At most one simulated presentation per calendar week is allowed, with at least six elapsed days between presentations. A 14-day subject cooldown is configurable. Event identity, normalized subject and action family prevent the tested rewordings from counting again even after cooldown. Explicit repetitions use the saved day. A different component can qualify after cooldown. A single-writer test outbox saves simulated history atomically before returning the neutral text “Your weekly check-in is ready in Hushmind.” No OS request, personal notification permission change, task scheduling change or persistent personal ledger exists.

Each simulated presentation rechecks policy, source-backed eligibility, history and the candidate. Twelve stale-candidate tests cover pause, disable, topic block, source exclusion, deletion, edit, forgetting, correction, reset, later denial, weekly opt-out and dismissal. All withheld presentation. Tests also cover reopening, revoked consent after resume, pre-reset edits, disabled captures, missing weeks, short DST weeks, checked tasks surviving reset and suppression clearing unrelated tentative records. No observed leakage in those cases. Broad suppression remains intentionally conservative. A correction or forgetting decision can still remove unrelated tentative progress.

## Evaluation

Run Tests/Weekly/run.sh in this worktree. [Initial results](benchmarks/3.4a/initial.txt) and [final results](benchmarks/3.4a/weekly.txt) retain the same outcome counts. The 24 fictional [English inputs and expected fragments](../Tests/Weekly/Natural.json) were frozen at 6500770 before the first run. The follow-up is exposed. The same developer authored the cases and implementation. These are small engineering checks, with no claim of blind independent quality validation.

| Test | Result |
| --- | --- |
| Supplied observations injected through the store | 14/14 exact weekly decisions, six messages and eight silences |
| Saved journal originals through ordinary analysis | 8/10 intended positive rows had some progress record, 5/10 yielded the expected message |
| Rendered positive checks | 5/5 contained the expected fragment and only one selected event |
| Expected silences | 14/14, including plans, retractions, unsupported speakers and attempts alone |
| Provisional candidates reaching the simulated scheduling gate | 0/24 received a ticket |

Natural rows 7 and 10 produced no observations. Rows 3, 8 and 9 had progress but the constrained renderer did not accept “only got halfway”, “managed to finish” or “passed”. This is a phrase and abstention check, not a measure of semantic precision on real journals. The supplied cases test typed decisions separately. The eight sheet examples are demonstrations. No expansion of the language rules or rerun of model selection took place.

[Progress and contextual checks](benchmarks/3.4a/progress.txt) passed the existing month, stale jobs, reopening, confirmation, denial, naming and ambiguity tests. [Integrity checks](benchmarks/3.4a/integrity.txt) passed 23 reported groups including rollback, populated older upgrades and FTS reset. Schema 10 is unchanged, so Build 13 stores require no migration.

## Measured costs

On this Apple M5 with 16 GB, optimized standalone Swift 6 measurements used fictional local SQLite stores. 110 saves including immediate inline analysis measured 2.52 ms median and 2.93 ms p95. This includes test date rewriting and excludes UI and transcription. For 60 reads capped at 100 events, existing period lookup measured 0.79 ms p95. Selection including the period read measured 5.86 ms median and 6.06 ms p95. SQLite page count did not change. One mock history occupied 267 bytes in JSON. No weekly data is written to a personal vault.

The initial process footprint increased by 8,290,328 bytes over the repeated read loop. Scoping temporary objects to the ranking pass reduced the sampled increase to 327,680 bytes. These are process samples after paired queries, not allocation peaks or per-message costs. [Ordinary search](benchmarks/3.4a/storage.txt) at 50,000 entries measured 1.56 ms warm p95 over 960 searches and 1.80 ms on 12 fresh connections with OS caches available.

## Actual application

The [final isolated app results](benchmarks/3.4a/native.json) cover 11 passed phases. Run HUSHMIND_QA_CONTROLS_ONLY=1 scripts/verify-app.sh memory, then scripts/verify-app.sh automatic and scripts/verify-app.sh launch. These use app.hushmind.lab.qa, disposable encrypted vaults, synthetic speech and fictional typed entries. The Memory controls opened both a message and a silent scenario in light and dark with reduced effects, closed the sheet, and exercised existing edit, correction, privacy and reset controls. No pixel captures or VoiceOver review. Two queue reopens checked provisional selection, absence of a confirmed candidate, task and Moodlet persistence and reset. Scheduling, mock ledger persistence and the supplied weekly histories were standalone simulations.

Five regular launches with a 50,000-entry query took 611.4–641.2 ms to rows and recorder. Initial fixture creation and upgrade launches took 1.90–1.99 s and exceeded one second. The Lab and QA arm64 bundles passed deep strict ad-hoc signature verification. The shipped Lab CDHash is 9f471b0db492174ba0f54c707e48150757c86a8d. Launch the experimental bundle at /Users/kavya/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app. No personal vault was opened.

The two preserved Build 13 copies use approximately 316 MiB by directory size. Five successful disposable Build 14 QA roots totaling about 1.5 GiB were removed after report verification, process checks, unmounted image checks and exclusive locks. Archived logs and profiles remain in .build/b14/qa-evidence. Filesystem clones can share physical storage. All six earlier diagnostic roots remain.

## Readiness

The boundary is ready for evaluating future research behind the existing extractor. The [Build 13 limitations](milestone-3.3b.md) remain. Coordinated clauses with an inherited speaker, unfamiliar phrasing, unresolved aliases, ambiguous disputes and unmarked repetitions can be missed. Subject matching is heuristic. A pause can silence a later return in the same window. One hundred recent observations can crowd out older ones. No inference is drawn from gaps. Before considering personal use, independently evaluate coverage, attribution, private tone and suppression, and design durable vault-bound revocation for real delivery. No 3.4B work or promotion is included.
