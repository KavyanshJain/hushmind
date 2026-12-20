# Hushmind codebase map

Reviewed through [3.3B](milestone-3.3b.md), following Lab checkpoint `6303ffb` on `codex/memory-lab-3-2a`, based on stable `4a46362` and the v5 checkpoint `3611bad`. Verify the checkout with `git status -sb` and `git log -1`. Start with [AGENTS.md](../AGENTS.md) and [the milestone log](development/3.3b-progress.md). This branch builds an experiment. Stable still uses schema 4.

## Native app

| Path under Sources | Responsibility |
|---|---|
| App/HushmindApp.swift, App/LabIdentity.swift | SwiftUI scenes, menu bar, lifecycle, allow-listed Lab or QA bundle and vault root. |
| Core/JournalSession.swift, Models.swift | Main-actor coordinator. Opens vault, attaches centers, pages Journal, drives capture, speech queue, event-driven entry processing, retention and shutdown. |
| Core/JournalVault.swift | Local keychain secret and encrypted APFS sparsebundle via hdiutil. Only the mounted root receives SQLite, staging and audio. Recovery checks the backing image. |
| Storage/JournalStore.swift | Serialized SQLite connection and file transactions, migrations, ordinary FTS5 search including original text, edits and transcription leases. v1 initial, v2 review/tasks, v3 standalone tasks, v4 moods, v5 memory and task events, v6 consent, manual links and suppression barriers, v7 renewed history grants and the per-entry queue, v8 observation provenance and pending alert validation, v9 live progress consent and indexed relationships, v10 names, scope and revision-bound disputes. Bind a MemoryCapture before live input. Unproven imports stay historical. |
| Speech/MicrophoneCapture.swift, LocalSpeech.swift | Local input, staged audio and network-denied whisper-cli process with temporary path inside vault. No resident model. |
| Review/ReviewAnalysis.swift, ReviewStore.swift, ReviewCenter.swift | EntryAnalyzing, reading segmentation independent of action authority, activity and progress evidence, shared completion and correction guards, conservative local rules, durable jobs and commit checks, saved choices and exclusions. ReviewCenter supports legacy QA. |
| Reminders/ReminderStore.swift, ReminderCenter.swift | Tasks, v5 lifecycle events, permission and notification reconciliation. Generic macOS alerts use per-app identifiers. |
| Moods/MoodModels.swift, MoodStore.swift, MoodCenter.swift, MoodCalendar.swift | Manual logs, confirmed and inferred labels with visible provenance. Calendar, ranges, chart aggregation and history. |
| Memory/MemoryModels.swift, MemoryStoreSchema.swift, MemoryStore.swift, MemoryCenter.swift | Protocol, transactional migration, source invalidation, suppression, epoch and consent checks, manual evidence grants, scoped pending exceptions, retrieval, user actions, lease validation and off-main work. |
| Memory/MemoryStoreProgress.swift | ProgressExtracting, bounded native rules, read-only timeline, explicit alias resolution, project peers and internal progressPeriod selection. MemoryStore prepares an opaque result, revalidates and consumes the analysis token inside ReviewStore’s transaction. MemoryStoreSchema owns the permitted views and cascading metadata. |
| UI/JournalView.swift, MemoryView.swift, RecorderView.swift, ReviewView.swift, ReminderView.swift, Mood*.swift | Presentation, correction provenance and shared search focus routing. JournalTheme.swift owns palettes, glass and contrast. PreferencesView.swift manages local options. |

JournalSession owns the centers and store lifetime. Capture commits first. Later speech writes the original, preserving user edits. Ordinary FTS and optional Memory share the vault and connection but have separate read paths. Memory uses current revision views and explicit source links. A change or exclusion removes dependents in the source transaction. Never use ordinary Journal search results as context. See [memory architecture](memory-architecture.md) and the [research register](memory-research.md).

## Build and verify

- XcodeGen inputs are project.yml, Config and Swift sources. Run `xcodegen generate` after file changes. The checked-in scheme remains Hushmind. Native arm64 macOS 26+, SDK and Xcode required.
- On stable, `scripts/build.sh` produces .build/Release/Hushmind.app. On this branch it produces .build/Experiments/3.2A/Hushmind Lab.app with app.hushmind.lab. The existing ignored .local/whisper-cli and .local/models/ggml-base.bin are the only speech assets required for building. Experimental GGUFs are isolated from the bundle and journal.
- `scripts/verify-app.sh memory` builds app.hushmind.lab.qa. Tests/App runs only under HUSHMIND_QA in an isolated .build/acceptance.* suite. Memory checks span two launches. SwiftUILoad verifies bound input, save completion and a searchable marker. Run `automatic` for stop/restart and real recognition of synthesized speech. Use `reviewPictures` for automatic native captures. Other phases include `retry`, `moods`, `moodPictures`, `review`, `launch`, `moodLoad`, `load` and `memoryLoad`. Voice checks use the local whisper.cpp public sample. Never substitute an existing personal vault.
- [Tests/Context](../Tests/Context) contains Build 13 checks, blind histories, separate Hinglish probes, event and pair scoring and long-entry measurements. See the [report](milestone-3.3b.md). The test harness writes under .build/b13. Keep .build/b12 intact.
- [Tests/Progress](../Tests/Progress) covers structured storage, the fictional month, stale work, supplied labels versus free text and incremental costs. Run Tests/Progress/run.sh, then use the compiled harness as described in the [report](milestone-3.3a.md). The structured injection hook is absent from the app.
- [Tests/Reliability](../Tests/Reliability) keeps the Build 11 regression cases separate from the independently frozen English journals. [Initial and exposed scores](milestone-3.2b.3.1.md) use Compare.swift and the two pinned source revisions.
- [Tests/Everyday](../Tests/Everyday) owns Build 10 acceptance cases and the independent fictional split. Its comparator uses Compare.swift without model predictions. See [methods and results](milestone-3.2b.3.md).
- [Tests/Intelligence](../Tests/Intelligence) owns pinned acquisition, the offline Metal worker, fictional splits, Whisper comparison, scorer, Swift hybrid replay, lifecycle and blinded review. See [protocol](benchmarks/3.2b.2/protocol.md) and [findings](milestone-3.2b.2.md).
- Tests/EntryUnderstanding/run.sh also accepts profile for reset timing. It takes `check`, `measure`, `development` or `heldout`. The last option is reserved for a frozen candidate. keychain.sh uses two ad-hoc signatures and a disposable encrypted vault. See [v7](consent-3.2b.1.md).
- Run Tests/{Storage,ReviewAnalysis,Moods,Reminders,MemoryIntegrity}/run.sh individually. Notification delivery modes are documented in [Moodlets](moodlets.md). Run `scripts/speech-smoke.sh` for synthesized speech and sandbox probes.
- `Tests/MemoryPerformance/extraction.sh` measures the actual rules. `Tests/MemoryPerformance/run.sh` measures the native store. Tests/MemoryLab is a separate Python + SQLite fictional ranking experiment. Run `python3 -B Tests/MemoryLab/run.py --profile full --output .build/memory-lab-evaluation` on a quiet machine. Keep benchmarks sequential.
- [Consent matrix and paired suppression tests](consent-3.2a.1.md) cover the v4 and v5 upgrades. Tests/MemoryIntegrity/suppression.sh compares the frozen v5 implementation against both v6 policies.
- Tests/App/DensityFixture.swift is shared by Tests/MemoryPerformance/density.sh and the isolated densityLoad QA phase. See [density results](benchmarks/memory-density-3.2a.1.md) for environment flags and sample sizes.
- Tests/MemoryLab/reconcile.py converts compatible aggregates and replays missing diagnostics. Run tests with `python3 -B -m unittest discover -s Tests/MemoryLab`. See [corrected metrics](benchmarks/metrics-3.2a.1.md).

## Reading order and limits

[Automatic workflow](milestone-3.2b.1.md) · [Roadmap](roadmap.md) · [Maintenance and verification](milestone-3.2a.1.md) · [Original milestone, screenshots and launch](milestone-3.2a.md) · [Evaluation method](memory-evaluation.md) · [Results](benchmarks/memory-3.2a.md) · [Privacy](privacy.md) · [Storage](storage.md) · [Speech](speech.md) · [Review rules](review-analysis.md) · [Reminders](reminders.md) · [Themes](design.md) · [Earlier verification](verification.md).

Manual memory and automatic unconfirmed progress share evidence and controls. The explicit whole-entry quote job remains a separate experiment. The research harness never opens user data. No semantic retrieval, conversation, derived notifications, sync or promotion. The mounted vault remains readable to sufficiently privileged local processes.
