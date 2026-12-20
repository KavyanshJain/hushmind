# Personal memory in Hushmind Lab

The journal is the historical record. Users can withdraw manual memories and tentative observations without editing the journal. The [v7 grant rules](consent-3.2b.1.md) extend the [previous suppression controls](consent-3.2a.1.md). Ordinary [entry analysis](review-analysis.md) works independently of the optional progress stage. Manage memory in Settings → Personal memory → Manage Memory and Privacy. This design runs on one Mac without an inference service. The stable app does not read this schema.

[Schema 8](consent-3.2b.2.md) leaves grants and suppression intact. Automatic feelings, task proposals, completions and progress candidates give no authority to write personal memories. The offline evaluation worker has no role in Memory.

## Build 16 weekly delivery

Two opt-ins default off. Confirmed progress can qualify with weekly encouragement enabled. Including literal first-person reports requires separate consent. Inferred fragments alone never qualify. A single optional weekly_state row inside the encrypted journal stores preferences, novelty fingerprints and one revision-bound ticket. No separate key or historical scan. Reset deletes the row. A transaction reserves the opportunity before delivery, so failure can cost a week. A generic notification carries a random token. Opening it requires current permission, the same local week, policy, sources and eligible selection. Pending analysis defers disclosure. Changes invalidate stale tickets and remove only weekly requests.

Checks run on launch, activation, wake, time-zone and day changes, relevant writes and a morning timer. New requests are immediate during 09:00–21:00 local time on the final three calendar days of the week. No agent runs after quit. Reopening or waking can catch the remaining window. Expired weeks are skipped. macOS Focus, sleep and user settings can delay or suppress banners.

## Build 15 progress limits

Schema 10 continues. Only eligible live input up to 256 KiB enters progress analysis. A cancellable sentence and clause pass carries quotation state and checks later corrections before retaining up to 12 reports through 16 KiB or 48 above that. Individual fragments over 2,048 bytes are skipped. A project frame stays in the literal evidence and applies only to its first clause. Status alone cannot establish personal completion. Disputes still require a unique prior identity across entries. Keep broad suppression where dependency independence is unknown.

## Weekly preview in Build 14

[3.4A](milestone-3.4a.md) keeps schema 10. Weekly selection is demand-driven. No new work runs on save or launch. Under one store lock and read transaction, use the existing progress period read for the local calendar week, from the first day through the next boundary, end exclusive. Use the caller’s week start and time zone, Gregorian saved day keys and the indexed last 100 permitted observations. Dates without a known occurrence use the report day and omit “this week” in the corresponding claim. Gaps contribute nothing. No FTS fallback or rereading of journal prose.

For a uniquely matched later denial, retain the ordinary confirmed record and withhold disputed evidence from weekly use. Existing denial dependencies cascade on edit, exclusion or removal. This check covers recorded disputes only. It cannot infer an unrecorded historical denial. Revisions, epochs, blocks, permission changes, paused analysis, manual corrections and suppression retain their existing authority. Broad suppression may silence unrelated automatic reports. A corrected manual description cannot silently inherit a former progress kind.

WeeklySelection accepts typed observations. A provisional self-report needs an explicit speaker and known scope. A checkmark supplies no wording. Attempts can accompany progress. Plans, ordinary activity, pauses and cancellations cannot lead a message. Pause or cancellation holds the matching subject for that window. Choose at most two distinct observations in the same confirmation class. Preserve action and object with constrained pronoun and time changes. No derived relationship becomes a claim. Only a fixed fictional catalog feeds the Lab sheet. The provisional store adapter and presentation simulator are compiled for QA and tests only.

For simulation, default opt-in is false. Recompute the selection under the store lock and compare the week, epoch, consent revision, barrier, selected memory and source IDs, revisions, confirmation and subject before producing a neutral envelope. Policy and history are checked twice. A previous week does not provide evidence for a new one. Use event and normalized action-object keys, connected project subjects, explicit repeat markers and day keys, subject dismissals and a configurable cooldown. Preview reads cannot consume an opportunity. The isolated single-writer mock saves fingerprints before returning a simulated envelope. Fingerprints are matching aids and can reveal guesses. Never export them or persist a personal ledger using this mock. Production delivery would need vault-bound reset and revocation, concurrency control and OS integration.

## Schema 10 and contextual progress

[Build 13](milestone-3.3b.md) shares completion-object, future-time and retraction checks between journal counts and progress. ReviewAnalysis still owns organisation, task and Moodlet extraction. Its output cannot grant memory permission. LocalProgressExtractor reads only the eligible current saved text, in bounded sentences and clauses. Direct reports remain unconfirmed. Subjectless diary fragments carry weaker provenance. The app never asks for mandatory review.

Normalize names with canonical Unicode composition, lowercase and whitespace collapse. Strip one leading Project token for comparison. Do not fold accents, truncate to a shared word or use recency as identity. A key is a candidate until an allowed explicit project reference or introduction supports it. An alias requires an explicit declaration at a start. Reject conflicting introductions, alias chains and ambiguous owners. Read peers by indexed key, resolving both seed and candidate membership against permission-filtered data. Consider up to eight alias rows and at most 100 returned events. Legacy v9 observations keep their original scope and exact-title behavior in a separate namespace. There is no automatic historical reassociation.

A precise denial of a completed, submitted, shipped or delivered object can withhold a unique earlier unconfirmed event from progress queries. Match the action family and literal object without guessing a pronoun. Each denial is a separate dependency on its current source revision. Removing or blocking one denial cannot remove the effect of another eligible denial. The writer’s confirmed wording takes priority. This is a reversible query decision. It never edits an original or deletes an independent task. A correction or broad suppression action continues to use the established barrier.

The internal progressPeriod API reads up to 100 permitted observations over a half-open range of local day boundaries (at most 32 elapsed days). Unknown event times retain the report-day fallback. The result distinguishes reported progress from plans, pauses and attempts. An open report says what was observed at that time. It cannot prove unfinished work today. Inferred fragments are excluded unless confirmed. Neither a direct report nor a confirmed quote validates an inferred relationship. No selection is delivered to the UI or a notification service.

## Schema 9 and progress in Build 12

The [3.3A report](milestone-3.3a.md) defines the portable behavior and its limits. JournalStore stamps new entries with the current consent revision. Existing rows start at zero. The current capture epoch, barrier and live ticket must also qualify. ReviewStore uses the ordinary durable analysis job for both text and transcripts. MemoryStore verifies the native source before background parsing, then verifies permission, source and token inside the transaction. It writes only after successful job consumption. Rejection of progress permission leaves ordinary analysis intact. Any SQL error rolls back the job and derived changes together.

MemoryStoreProgress supplies a bounded English parser and indexed timeline. Each observation is an unconfirmed extractive record (quote algorithm 2) with an exact source revision and its own memory_progress child. The original whole-entry quote experiment remains algorithm 1. Algorithm 2 does not enter its keep-list. Only a deliberate confirmation can make an unchanged observation available in memoryContext. Edits to wording or validity and explicit corrections detach classification. Ordinary Journal search and reminder scheduling never consume progress records.

The allowed_progress view requires visible, current evidence and active memory. The permitted_progress view resolves a bare title only with a visible start. A peer query resolves its seed and returns other allowed records matching the exact binary project string. The source of a title introduction remains a live dependency. Hiding or losing that introduction removes the relationship without deleting another source’s independent activity. There is no persistent inferred person or project profile. Cascades remove metadata on source invalidation or reset.

## Full reset in Build 10

The reset transaction owns the serialized store connection. For the records deletion only, a temporary SQLite authorizer ignores the INSERT from the named FTS deletion trigger into memory_search. After that statement the callback is cleared. A single external-content FTS delete-all replaces per-row retokenization. Cascades, secure deletion, preserved-record cleanup, job deletion, policy and epoch changes stay in the same transaction. Single deletes keep their trigger. SQLite provides one authorizer slot. Any future connection-wide policy must compose with this narrow exception. Fault tests verify rollback after the FTS clear, then fresh writes, indexed deletion and integrity after success.

## Layers and trust

| Layer | Current owner and boundary |
|---|---|
| Evidence | JournalStore owns written and spoken entries. Only current saved text from eligible entries is available to Memory. A generated reading copy cannot serve as evidence. An independently saved manual memory has user authority. |
| Episodic | A saved record can link several exact revisions and describe an event approximately. No automatic timeline reconstruction. |
| Semantic | The same record can express a preference with a validity interval. There is no hidden extraction of traits, names or feelings. |
| Autobiographical | Deferred. Any future summary needs citations and dependency invalidation. It cannot become a new source. |
| Working | Short-lived editor snapshots, bounded results and leased work. Drop stale results. No persistent model session. |
| Control across layers | Exclusions, topic blocks, user decisions, permissions, pause, history consent and reset epochs. |

```mermaid
flowchart TD
    C[Capture / local Whisper] --> E[entries]
    E --> J[entry_search and ordinary Journal]
    E --> H[memory_selectable]
    H --> G[memory_allowed]
    H --> T[Deliberate selection for one memory]
    T --> V
    R[entry_reviews exclusions] --> H
    P[policy and blocks] --> H
    G --> S[Leased quote]
    S --> V[Revalidate inside write transaction]
    U[Manual wording] --> V
    V --> M[records, evidence, decisions]
    M --> F[memory_search]
    F --> A[memory_visible and source checks]
    H --> A
    G --> D
    A --> B[Memory management]
    A --> D[Permission, pause, confirmation and validity checks]
    D --> W[Bounded context]
```

Privacy restrictions win, then manual corrections, confirmed or explicitly supplied knowledge, direct permitted evidence, automatic proposals and finally model interpretations. An unconfirmed quote has no right to supply facts. The store never resolves two conflicting personal claims by guessing. Corrected records sort first in permitted context. Adding a source-backed manual interpretation cancels outstanding proposals for those sources. An independent manual assertion may disagree with some other record. No semantic conflict detector or identity merger is present.

## Store and clocks

[JournalStore](../Sources/Storage/JournalStore.swift) sets foreign keys, WAL, in-memory temporary query storage, full sync and the single-connection lock. After earlier migrations, [MemoryStoreSchema](../Sources/Memory/MemoryStoreSchema.swift) migrates v4, v5 and v6 to schema 7 transactionally. The v4 path includes [task history](../Sources/Reminders/ReminderStore.swift). A v5 upgrade revokes retrospective permission, abandons old jobs, advances the epoch and preserves existing memories, corrections and restrictions. Linked memories requiring renewed consent remain hidden until it is granted. The version marker moves last. Opening a newer unknown schema fails. [Integrity checks](../Tests/MemoryIntegrity/run.sh) compile the prior source, force rollback and terminate a real writer mid-transaction.

| Data | Semantics |
|---|---|
| entries.memory_revision / memory_epoch | Revision starts at 1 at upgrade or insertion. A material text, kind or capture-time change advances it. The original recording transcript is never a second memory input. The app snapshots consent when a draft opens or before microphone input. A capture ticket binds the vault mount and entry ID to a consent revision and suppression barrier. Only continuously authorized captures receive the live epoch. A missing or stale ticket, including recovered audio, keeps the source historical. |
| memory_records | UUID, epoch, version, wording, event description, optional validity interval, learned and modified times, method, algorithm revision, confirmed and corrected flags. Methods are manual, selected evidence and extractive quote. Algorithm 2 identifies progress excerpts. No model confidence score is implied. |
| memory_versions | Action, version and transaction time for creation, edits, corrections and confirmations. No retained copies of superseded text. This is a decision history, not a time machine for reconstructing deleted wording. |
| memory_evidence | Many-to-many edges to entry UUID, source type and exact revision. The passage is the entire current displayed entry. No detached cached quote. Source edits, deletion or exclusion remove *every* dependent record, including a user's linked wording, plus links, versions and jobs. |
| memory_search | External-content FTS5 on memory wording and event. Triggers maintain postings. Rebuild reads surviving records only. Management results join the policy views, even after a rebuild. |
| memory_policy, memory_blocks | Vault-local singleton with consent, pause, history, epoch, reset time, automatic cutoff and salt. Blocks keep the requested phrase and folded key for display and matching. |
| memory_suppressions, memory_source_veto | Scoped or global salted digests and source identifiers for durable user decisions. These are privacy restrictions retained through reset. |
| memory_manual_links | Explicit selection authorizes one source revision for one saved memory in management. Analysis rechecks independent eligibility. |
| memory_preserved | A reviewed exception for an unrelated pending source. Scoped to revision, epoch and suppression barrier. |
| memory_jobs | Source ID, exact revision, epoch and single-use claim token. Opening a vault releases interrupted claims. No text queue or periodic scanner. |
| journal_tasks, task_lifecycle | Creation and completion timestamps are nullable. Old tasks remain unknown. Record creation, reschedule, marking done and cancellation with the due time then in force. Marked done is a user action, never independent proof of accomplishment. Cancellation is a store API. Existing reminders remain under ReminderCenter. |

Event time can be an approximate user phrase such as “the week of the move” or absent. Validity is a separate half-open interval [start, end). Missing bounds impose no filter and do not assert a precise date. The editor uses local day boundaries. The learned time is when a record was created, even for a historical event. A correction records when the mistake was corrected. To describe a genuine change, keep separate records for the former and new periods. Historical retrieval tests validity at the requested instant using current corrected knowledge. It does not pretend to know what had been written at a past transaction time. Audio expiry leaves the passage, evidence revision and recording date intact.

## Operations and failure boundaries

[MemoryStore](../Sources/Memory/MemoryStore.swift) exposes manual management even if automatic use is disabled (the default) or paused. [MemoryCenter](../Sources/Memory/MemoryCenter.swift) mediates asynchronous calls, drops superseded reads and drains operations before vault shutdown. The editor links at most five entries. A storage call accepts at most 32 edges and a page returns at most 100 records. The normal Memory page requests 24 plus a lookahead. Journal capture, search and Moodlets require no loaded model.

| Action | Consequence |
|---|---|
| Edit | Replace wording and confirm, retain correction status, suppress automated replay of the former wording. Stale version requests fail. |
| Correct | Replace mistaken wording and give the decision precedence. Veto automatic proposals from linked sources. |
| Confirm | Promote unchanged wording after checking identity, permissions and version. |
| Delete | Remove the record and prevent automatic replay of matching wording. |
| Forget or reject | Also veto the original source for automatic proposals. Keep a different decision reason for each. |
| Dismiss | Remove a particular proposal and suppress matching text for its linked sources. With no source, use a global digest. |
| Exclude | Use Entry Actions to exclude the source. Linked memories disappear. Re-inclusion does not restore them. Ordinary Journal access, user-managed tasks and independently logged moods remain. |
| Block person or topic | Hide matching entries, their interpretations and matching wording or event fields. Unblocking may make these visible again. No inferred person identity. |
| Pause or revoke | Cancel pending work. Management remains available. Context returns nothing. Revoking retrospective access hides old links. |
| Reset | Delete manual and derived rows, versions, edges and jobs, invalidate FTS, increment epoch and revoke retrospective consent transactionally. Keep policy restrictions, entries, audio settings, reviews, moods, ordinary search and reminders. |

Delete, forget, reject and correction advance a suppression barrier. By default earlier sources become manual-only for new suggestions and unconfirmed quotes are cleared. Users can review up to 32 eligible pending items and explicitly keep unrelated work. The store rechecks this choice alongside the new suppression rules. Source IDs alone do not establish independence. The user can still deliberately select a permitted entry. Matching folds case, accents and width, skipping punctuation and whitespace. This can overblock substrings and miss nicknames, other scripts and fresh paraphrases. Digests are suppression aids, not anonymous identifiers. Neither a digest nor a phrase rule can establish conceptual erasure. A manual copy made without links has no discoverable source dependency.

A continuously authorised live capture carries the current epoch. A deliberate historical grant must be newer than the stamp on a protected source. A stale or inactive manual edit also protects the revised entry. Delayed transcription preserves capture-time eligibility. Resuming alone grants nothing. Individual manual evidence remains independently authorised for management. The [history tests](../Tests/MemoryIntegrity/HistoryGrants.swift) exercise the boundaries.

A separate store-level verbatim quote experiment remains available. It checks eligibility at queue and claim, then consumes the matching lease and rechecks epoch, revision, exact bytes, permission, blocks and vetoes in the commit transaction. Journal passages cannot grant permission, dispatch tools or cause notifications. The UI does not run a background extraction scheduler. Confirmed context uses memoryContext. Internal observation queries use progressEvents and carry no authority to take action. The separate [fictional laboratory](memory-evaluation.md) has no connection to a user vault.

## Passage references proposed for a future milestone

Today the minimum evidence unit is one complete current journal revision. A future evidence edge should store the source UUID, source kind, revision and a half-open byte range in its exact original UTF-8 representation. Check bounds and require both endpoints to fall on Swift Character boundaries before slicing. Test combined accents, emoji sequences, mixed scripts and line breaks. A range needs no persistent second copy of the passage. An optional keyed digest could reject a mismatched slice before display. Never normalize, truncate or reflow the source before applying offsets.

A source edit, exclusion or deletion must invalidate every old edge, cached slice, pending job and derived result in the same dependency transaction. Do not silently relocate a stale quote using fuzzy text matching. Re-anchoring requires a fresh decision against the new revision. Permission must hold at selection, context assembly and commit. Supply the smallest sufficient authorized span. Add neighboring text only with a recorded dependency and its own checks.

Give independent facts separate IDs and edges even when they share one entry. Forgetting one interpretation would invalidate its spans and descendants. Overlapping spans, unknown dependencies and paraphrases remain restricted until reviewed. Keep full-entry exclusions authoritative and fall back to whole-entry invalidation wherever safety is uncertain. There is no passage extractor, cross-revision anchor or semantic selector in 3.2A.1.

## Storage limits and future integration

The Lab bundle uses a separate login-keychain service, application support directory, notification namespace and AES-256 APFS image. The standalone tests use temporary fictional stores. SQLite files, WAL, shared memory, FTS, audio and staging for the real app live on the mounted volume. The local speech process runs with network denied and the volume as its working and temporary directory. See [vault limitations](privacy.md). The app disables restoration and Writing Tools in memory editors. Treat all journal text as data.

Forgetting here is at the application level. [FTS5 secure-delete](https://www.sqlite.org/fts5.html#the_secure_delete_configuration_option) is enabled for memory postings. This does not purge all SQLite free pages, [WAL frames](https://www.sqlite.org/wal.html), filesystem copies, snapshots, swap, application memory or backups. [In-memory temporary query storage](https://www.sqlite.org/tempfiles.html) does not eliminate transaction sidecars. No claim of forensic sanitization is made.

Future entities, relationship edges, embeddings, reflection caches, goals and encouragement requests must inherit the source set, revision and epoch, require policy rechecks on every path and invalidate when *any* dependency is lost. Their reset migrations must remove indexes and cancel only derived notifications. Only the bounded project membership described above ships in this experiment. Keep model adapters behind [offline protocols](../Tests/MemoryPerformance/ModelProtocols.swift). Require provenance and distribution review before installing a model. For Android, reuse the SQLite semantics and fixture corpus, implement platform-specific encrypted storage, hardware-backed key access, scheduling and accessibility. Port the normalization and time-boundary tests before sharing data. No synchronization is implemented.
