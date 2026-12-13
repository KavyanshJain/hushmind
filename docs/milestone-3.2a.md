# Hushmind Lab · Milestone 3.2A

**Experimental delivery for planning review.** Apple silicon, macOS 26 or newer. Marketing version 0.3.2, build 6. Branch `codex/memory-lab-3-2a` from stable `4a46362`. Implementation checkpoint `a778c33`. No production migration, algorithm promotion or 3.2B work.

## Launch and try it

From the experimental checkout on the build Mac, open the separate app.

```sh
open "$HOME/.codex/worktrees/memory-lab-3-2a/Vibes/.build/Experiments/3.2A/Hushmind Lab.app"
```

For another checkout, follow the [Lab build instructions](../README.md). The build is locally ad-hoc signed. It has no Developer ID or notarization. The first launch provisions a new vault and key. Use fictional data. Quick Capture is in the Lab menu and journal. The global recorder shortcut stays with stable. Quit Hushmind Lab from its menu to seal the vault.

1. Write a fictional journal entry. In **Memory**, press **⇧⌘M** to save a thought independently or select up to five eligible entries. The detail view shows each supporting entry and can open it.
2. Press **⌘F** to search memories or **⇧⌘F** for Journal. Edit the wording or period. Use **Correct a misunderstanding** when the earlier interpretation was mistaken. For an actual change, close the previous period and create a new memory. Unknown dates can remain empty.
3. The actions menu supports rejection, dismissal, forgetting and deletion. Unconfirmed records can be confirmed. A source can be excluded from analysis. Editing, deleting or excluding an entry removes all memories linked to that revision, including manual ones. Changing a memory leaves its journal sources intact.
4. **Privacy** controls permission, pause, older history, phrase blocks and a separately confirmed reset. Reset removes all saved memories including manual ones. Older sources require explicit permission afterward. Existing exclusions and blocks survive. Journal text, transcripts, recording retention, Moodlets, tasks, reminders and ordinary search remain independent.

This Lab exposes manual Memory in the sidebar during testing. Automatic use defaults off. The store can process single-use verbatim quote jobs for tests. There is no automatic scanner, inference loop, generated reflection or model selection in this release. Confirm and reject paths for experimental records are exercised in storage tests. The comparison rankers are separate from the app's FTS search.

**Important trade-offs.** Delete, forget, reject and correction also discard other unconfirmed quotes and block automatic use of all earlier sources. Explicit selection remains available within policy. Topic matching can hide too much or miss fresh paraphrases. Blocking hides matching content and unblocking can reveal it. An independent manual copy has no source link. Version history keeps decisions and times without obsolete wording. Application-level removal cannot guarantee erasure from WAL, free pages, snapshots or backups. See [architecture and reset semantics](memory-architecture.md).

## Native captures

Only fictional content from the app's own QA windows. The last pair uses SwiftUI accessibility environment overrides in the QA build.

| View | Light | Dark |
|---|---|---|
| Search and linked evidence | ![Search in light appearance](screenshots/memory-3.2a/memory-evidence-light.jpg) | ![Search in dark appearance](screenshots/memory-3.2a/memory-evidence-dark.jpg) |
| Permission and pause controls | ![Privacy in light appearance](screenshots/memory-3.2a/memory-privacy-light.jpg) | ![Privacy in dark appearance](screenshots/memory-3.2a/memory-privacy-dark.jpg) |
| Reduce Motion and Reduce Transparency | ![Reduced effects in light appearance](screenshots/memory-3.2a/memory-accessibility-light.jpg) | ![Reduced effects in dark appearance](screenshots/memory-3.2a/memory-accessibility-dark.jpg) |

## Isolation and integration evidence

- **Build and source inspection.** The Lab product has its own app name, menu icon, preferences domain and notification namespace. The identity check expects `app.hushmind.lab`, and the production path is absent from the Lab vault resolver. Application Support uses the bundle ID, the login keychain service adds `.vault`, and the encrypted APFS volume contains database, audio, staging and speech temporary files. Symlinked vault roots and images are rejected. The helper runs with network denied. The QA build uses `app.hushmind.lab.qa`, a separate preferences domain, suite-specific keys and disposable vaults. No journal content went to a service or test log.
- **Real native app, instrumented release configuration.** QA asserted its open SQLite location inside the fixture mount, rejected stable notification identifiers and reported no registered global shortcut. It upgraded fictional v1, v3 and populated v4 journals, reopened them, recovered an abandoned mount, retried an incompatible speech model with the bundled one, edited a transcript, kept the original through audio expiry and recovered pending work. Review, confirmed feelings, tasks, reminders, manual Moodlets, exclusions, paging, backdating, calendar and chart drill-downs passed. Local AppKit input covered entry selection, linked and unlinked memories, editing, source navigation, keyboard search and dismissal, pause, reset cancellation, reset and verification of journal access with old Memory evidence hidden.
- **Notification Center.** Separate ordinary and provisional test bundles verified calendar registration, a rescheduled task with three registered actions, closed-app delivery, and clearance upon completion. Permission fallback, action routing, snooze and stale actions used simulations.
- **Standalone tests.** SQLite migration rollback, writer death, v5 reopen, job invalidation, source correction, FTS rebuild and consistency passed. Historical task creation and completion remain unknown for migrated tasks. New creation, reschedule, mark-done and cancellation events retain their actual times. A completion mark is distinct from evidence of achievement. Storage, review rules, Moodlets calculations and reminder persistence passed. English speech, denial and cancellation probes passed. No new memory model was downloaded.
- **Bundle checks.** The final Lab build and nested helper passed deep strict signature verification. The stable checkout remained clean at `4a46362`. Its existing bundle passed signature verification and the executable retained SHA-256 `09f247861faa0e6e799f35e2ad2d8374678b6d13a79630f071344d61797ad523`. Neither a production vault nor its key was inspected. The delivered app was checked as an artifact. Runtime automation used the separately identified QA counterpart. Simultaneous operation alongside a personal stable journal was deliberately left untested.

The [code map](CODEBASE_MAP.md) lists test commands. The default `scripts/verify-app.sh` runs the upgrade and recovery cycle. Named phases include `retry`, `memory`, `review`, `reviewPictures`, `moods`, `moodPictures`, `launch`, `moodLoad`, `load` and `memoryLoad`. Run them serially. Window checks depend on the macOS graphical session. Several earlier runs missed focus or click transitions. The revised harness waits for settled frames and visible targets and dispatches key commands to the owning window. Some capture settling delays remain.

## Acceptance and limits

All four app performance thresholds passed. Regular launch was 693.2 ms median, Moodlets opened in 88.39 ms, month navigation was 38.62 ms p95 and 50k-entry search during local transcription was 99.49 ms p95. With additional memory work, search reached 102.04 ms p95. Regular launch and Moodlets opening were slower than the previous measurements. All-history SQL rose from 1.47 to 1.90 ms p95. The [full report](benchmarks/memory-3.2a.md) includes the original 294.86 ms search miss, the improvement, resources, quality denominators and the negative experiments.

The general-purpose completion rules failed the 99% precision requirement. Relevant IDs were only 14% of the top ten for aliases on one held-out set despite perfect recall. Obsolete facts, name collisions and failure to abstain remain material risks. Structured metadata results require supplied labels. Two synthetic Romanized Hinglish speech checks failed, and one synthesized English review example missed the name Maya. No semantic model score, live microphone capture, full keyboard-only traversal, live VoiceOver, physical notification action clicks, visible banner check, full-machine network audit or forensic erasure test is claimed.

## Review and next decisions

The explorer used gpt-6-luna high, persistence and independent read-only review used gpt-6.3-astra high, evaluation used gpt-6.2-sol high and app integration used gpt-6.2-sol medium via explicit delegation. The primary session's requested Astra high configuration could not be independently verified. Review led to epoch-bound permission changes, an interval editor, clearer removal warnings, revised temporal fixtures, off-main retry and sharper distinctions between prefiltering and ranking. See the [progress log](development/3.2a-progress.md).

- **Retain for experiments** the revision and reset controls, editable history, explicit evidence, separate journal search, incremental indexing and repeatable baselines.
- **Investigate in 3.2B only after approval** extraction quality, distinguishing same-name people, confirmed time intervals, changed preferences, contradictions and abstention. Compare actual extraction with supplied facts on new independent examples.
- **3.2C depends on** approved local embedding artifacts, retrieval on permitted evidence and quality, deletion and resource checks for hybrids. **3.2D depends on** an approved local reader and independent claim-level evaluation. The [research register and protocols](memory-research.md) list candidates and untested designs.
- **Planning decisions** include how conservative suppression and automatic confirmation should be, the later move of inspection and controls into Settings, new evaluation budgets and any promotion. Unconditional recency, unconditional link expansion and the fixed overlap gate have insufficient support. No next milestone was started.
