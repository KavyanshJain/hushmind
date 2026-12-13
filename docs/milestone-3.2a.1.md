# Hushmind Lab · 3.2A.1

Experimental maintenance of [3.2A](milestone-3.2a.md) on `codex/memory-lab-3-2a`, starting at `1593fb3`. Marketing version 0.3.2, build 7. Stable remains at `4a46362` with schema 4. Use fictional inputs. A Lab vault upgraded to schema 6 cannot be opened safely by an older build.

```sh
open "/Users/kavya/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app"
```

## What changed

1. The v5 initial policy and migrated entries both had epoch zero. The populated upgrade test even relied on that mistake. V6 starts a new policy epoch, resets retrospective consent and stores capture provenance separately from editable dates. A historical selection is scoped to one revision and memory. Revoking history hides dependent records. New captures, paused capture, import, recording, transcription, revisions and reset follow the [eligibility matrix](consent-3.2a.1.md). The automatic queue is an explicit storage experiment. The Lab contains no scanner.
2. The old blanket cancellation also lost unrelated work. Phrase blocks now cancel affected jobs. Four broad decisions keep the conservative default for earlier entries. A user can specifically preserve unrelated pending work against a validated snapshot. The [paired v5/v6 tests](consent-3.2a.1.md#paired-fictional-comparison) kept all 96 reviewed items through reopen and withheld all 32 unreviewed controls. Every arm still proposed 32 of 32 newly written paraphrases. Treat uncertain material as manual-only. A fresh paraphrase can evade this policy if explicitly queued. Independent manual copies and forensic removal are outside the guarantee.
3. The old interface put conflicting texts side by side without identifying which one the user endorsed. **Edit** updates the saved wording. **Correct** records an explicit correction and makes its precedence clear. A later edit keeps the correction status. The original entry, date and optional validity interval remain distinct. No contradiction classifier runs. [Future passage references](memory-architecture.md#passage-references-proposed-for-a-future-milestone) specify revision-checked UTF-8 ranges, grapheme boundaries, minimal context and dependency invalidation.
4. The historical fixed-ten ratio measured candidate relevance. [Version 2](memory-evaluation.md) separates ranking, selected context and unevaluated answer generation. The [comparison](benchmarks/metrics-3.2a.1.md) and [aggregate](benchmarks/metrics-3.2a.1.json) preserve historical stages and reconcile nine targeted replays without replacing old timings or changing held-out data. Eighteen metric regressions passed. The generated 5,148 IDs represent 5,006 distinct strings in 429 instances of one story family. The 35 authored questions are unchanged. Supplied metadata, aliases and visibility labels limit generalization.
5. At 3,000 held-out entries, aliases reached 100% Recall@10 and filled all 1,904 relevant slots among 13,600 returned slots for answerable queries. That makes 14% the ceiling here. Across all questions, forwarding ten yielded 11.7% selected precision and 14,416 irrelevant positions. All 1,360 answerable prompts had sufficient evidence, yet all 272 unsupported prompts also received context. The combined overlap gate withheld context for 136 of 272 unsupported prompts and left only 680 of 1,360 answerable prompts sufficient. Wrong-person and obsolete hits are distractor measurements. They establish neither a persistent identity merge nor a fabricated answer. The 98% claim-support goal remains unmeasured.

## Native evidence

Fictional captures from the separately signed QA build. Reduced effects were injected into SwiftUI's environment. The screenshots and control checks cannot establish live assistive-technology behavior.

| State | Light | Dark |
|---|---|---|
| Edited wording | [Light](screenshots/memory-3.2a.1/memory-edit-light.jpg) | [Dark](screenshots/memory-3.2a.1/memory-edit-dark.jpg) |
| Correction after reopen and rebuild | [Light](screenshots/memory-3.2a.1/memory-evidence-light.jpg) | [Dark](screenshots/memory-3.2a.1/memory-evidence-dark.jpg) |
| Reduced motion and transparency | [Light](screenshots/memory-3.2a.1/memory-accessibility-light.jpg) | [Dark](screenshots/memory-3.2a.1/memory-accessibility-dark.jpg) |
| Privacy while paused | [Light](screenshots/memory-3.2a.1/memory-privacy-light.jpg) | [Dark](screenshots/memory-3.2a.1/memory-privacy-dark.jpg) |
| Review of pending work | [Light](screenshots/memory-3.2a.1/memory-pending-light.jpg) | [Dark](screenshots/memory-3.2a.1/memory-pending-dark.jpg) |

### Reliability investigation

The [prior incidents](development/3.2a-progress.md) involved sheet transitions, keyboard focus, controls, reset and a save under load. This run recorded all attempts. It did not establish a single cause for every earlier incident.

| Trial | Observed | Response |
|---|---|---|
| Pilot | A transparent focus marker was unavailable. | Check the real editable responder against the target field and require the query binding to change. |
| Field geometry | Two pairs passed, then search focus failed on the third reopen. | Consolidate shortcut ownership. |
| One SwiftUI shortcut owner | First launch passed, reopen missed focus. | Share an enum focus binding and instrument the route. |
| Key-window condition | Use Selected stalled when all sheet clicks required a key window. | Apply that condition to keyboard delivery in the main window only. |
| Shared focus | One pair passed, then the intended Memory action never saw Command-F. | Replace competing hidden SwiftUI find shortcuts with one window-scoped AppKit handler using exact modifiers. |
| Window routing | Three consecutive two-launch passes. | Keep the tests for edit, correction, proposal confirmation, reindex, relaunch and both reset paths. |
| Expanded pending review | One complete pair passed. The second passed its first launch, then ScreenCaptureKit failed while capturing Privacy. | The failed QA process hung after reporting. It was stopped and its disposable mount detached. Added shutdown on reported QA failure and separated controls from screen capture. |
| Final controls | Three consecutive pairs passed with stricter post-reset search. | Run `HUSHMIND_QA_CONTROLS_ONLY=1 scripts/verify-app.sh memory` three times. The expanded flow checks default-off selection, then explicitly keeps, completes and confirms the unrelated job. |

The native Moodlets flow passed. The separate review and reminder flow once missed the appointment confirmation after creating manual tasks. QA now waits for the editable text view and expected input, then sends Command-Return to the owning window. Both subsequent runs passed, including linked and manual tasks, confirmation, cancellation, snooze and reminder settings. A single root cause for the earlier missed click is unproven.

After the failure, one QA process opened a vault but remained idle before the fixture workload. It was stopped and detached. A new launch deadline caught another missing journal scene and sealed the fixture. The QA launcher now ignores saved window state. These two attempts produced no timing rows.

A fixed wait cannot show that SwiftUI has received the editor change. [SwiftUILoad](../Tests/App/SwiftUILoad.swift) now waits for the bound length and correct responder, suspends inserts through submission and checks commit, panel closure and a unique searchable marker. Readiness waits use monotonic deadlines. The QA diagnostics use control names and state flags. The native tests deliver app-local events and set search queries through the session in performance trials. The script seeds a public sample and fictional SQLite data. No real microphone recording or user-vault testing was required.

## Regression and performance

Use `scripts/verify-app.sh` separately with `launch`, `moodLoad`, `retry`, `memory` and [active workload options](benchmarks/memory-density-3.2a.1.md#native-app-during-active-transcription). [QA measurements and attempt history](benchmarks/density-3.2a.1.json) use phases and aggregate counters only. [The earlier reference](benchmarks/app-3.2a.json) is unchanged. These timings were collected at `c2f245e`. Later QA coverage of the pending decision sheet does not enter the timed paths.

| Native QA observation | 3.2A | 3.2A.1 | Threshold |
|---|---:|---:|---:|
| Regular sealed launch median, 50k | 693.2 ms | 685.0 ms | <1,000 ms |
| Moodlets open, 4,080 visible observations | 88.39 ms | 87.52 ms | <300 ms |
| 48 calendar months p95 | 38.62 ms | 40.49 ms | <100 ms |
| Journal search p95 during speech, 50k | 99.49 ms | 99.083 ms | <200 ms |
| Same with 2k memories and concurrent writes | 102.04 ms | 105.673 / 105.275 ms | <200 ms |
| Moodlets idle CPU, one core | 0.040% | 0.399% | Reference |

The initial fixture creation and import took 1,982.4 ms. The five regular launches to displayed rows and recorder took 700.6, 672.8, 696.1, 685.0 and 684.2 ms. Navigation and concurrent search were slightly slower, and the idle observation rose by 0.359 percentage points. No causal inference from one short interval. All four targets passed. The [separate density report](benchmarks/memory-density-3.2a.1.md) includes six standalone workloads and six live speech trials. At 100k / 100k the 176.688 ms ordinary search p95, 234 ms single typed save and single 3.79 s standalone reset after exclusions warrant attention. No performance claim is made for live semantic processing.

- **Native QA app** used isolated encrypted APFS vaults, a QA keychain service, preferences, notification ownership checks and no global shortcut. Retry exercised a deliberately invalid model, then the installed local recognizer. The edited displayed transcript, searchable original and typed entry survived audio-only expiry. Real release signing is a separate check.
- **Swift store and test doubles** passed all 13 integrity groups with fresh, populated v4 and populated v5 journals, authorization failures and killed processes, recovery, idle and in-flight permission changes, stale results, correction, exclusion, policy barriers, clock changes, imports and reset. Storage, Moodlets, review analysis and simulated reminder checks passed. The paired suppression arm simulates correct human judgment. The Python ranking and context tests use only fictional data.
- **Speech and offline operation** used installed assets only. The loopback probe connected outside the speech sandbox and was denied inside. Injected microphone denial left no file. Active cancellation and English recognition passed. The smoke script exited 1 because both synthetic Hindi and English mixed-language cases again missed recognition criteria. No new model was selected or downloaded.
- **Limitations** include live VoiceOver, complete keyboard-only traversal, real notification banner actions, physical microphone capture this round and simultaneous operation with stable Hushmind. The native UI checks use AppKit events. No access to personal entries or a production-vault upgrade was needed. Mounted data can be read by privileged local processes. Application-level deletion cannot guarantee forensic erasure.

## Review, isolation and decisions

The earlier independent review found a way a blocked, preserved quote could survive a permission cycle and flagged omitted free-text event digests, an ambiguous initial eligibility assertion and misleading upgrade copy. All four were corrected and checked again in independent closeout. The last review found that a post-run search could pass before the debounced results replaced the prior page. The timed workload uses distinct publisher observations. The final QA assertions require one hit per fixture query, including after reset. Six original fixtures passed the extra checks after reopening. Cross-build QA unlocks took several seconds, and the seventh failed at the keychain. Testing switched to equivalent fresh vaults for the remaining configurations. Four same-build trials (50k control, 50k / 2k, 100k / 25k and 100k / 100k) passed both live and after relaunch. Search p95 in that order was 100.906, 94.230, 111.847 and 181.264 ms. The largest repeat took 335.760 ms for one typed save. See [the follow-up table](benchmarks/memory-density-3.2a.1.md#verification-after-independent-review).

The requested implementation assignments used GPT-6.3 Astra High for storage integrity and GPT-6.2 Sol High for evaluation. Independent reviews used GPT-6.3 Astra High. UI and native integration stayed with the primary session. The primary runtime identity could not be independently certified. The existing map avoided a separate exploration pass.

Retain the experimental Memory sidebar until the planned 3.6 move to Settings and contextual controls. Before future work, agree on whether reviewed exceptions justify the burden, what to do about fresh paraphrases and uncertain dependencies, and which independent scenarios and claim-level adjudication rules should gate any reader. Set foreground latency expectations for high-density resets and indexing. There is no promotion, passage extraction, new model or 3.2B implementation here.

### Delivery checks

Implementation through `a51e5bd`. The final Lab build from `scripts/build.sh` has bundle ID `app.hushmind.lab`, an arm64 executable and the original local speech assets. Deep strict ad-hoc signature verification passed for the bundle and its helper. No distribution signature or notarization is claimed. All live workflows above ran in the separately identified QA app, leaving the ordinary Lab and stable journals unopened. No QA volumes remained mounted at handoff. The stable checkout stayed clean at `4a46362`. Its signed executable SHA-256 remained `09f247861faa0e6e799f35e2ad2d8374678b6d13a79630f071344d61797ad523`.

See the [engineering log](development/3.2a-progress.md) for checkpoint history. Only the existing [experimental branch](https://github.com/KavyanshJain/hushmind/tree/codex/memory-lab-3-2a) is a delivery target.
