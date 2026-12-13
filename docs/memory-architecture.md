# Personal memory in Hushmind Lab

The journal is the historical record. A memory is a user's selection or interpretation that can be withdrawn without editing the journal. This design runs on one Mac without an inference service. The stable app does not read this schema.

## Layers and trust

| Layer | Current owner and boundary |
|---|---|
| Evidence | JournalStore owns written and spoken entries. Only current displayed text from eligible entries is available to Memory. An independently saved manual memory has user authority. |
| Episodic | A saved record can link several exact revisions and describe an event approximately. No automatic timeline reconstruction. |
| Semantic | The same record can express a preference with a validity interval. There is no hidden extraction of traits, names or feelings. |
| Autobiographical | Deferred. Any future summary needs citations and dependency invalidation. It cannot become a new source. |
| Working | Short-lived editor snapshots, bounded results and leased work. Drop stale results. No persistent model session. |
| Control across layers | Exclusions, topic blocks, user decisions, permissions, pause, history consent and reset epochs. |

```mermaid
flowchart TD
    C[Capture / local Whisper] --> E[entries]
    E --> J[entry_search and ordinary Journal]
    E --> G[memory_allowed]
    R[entry_reviews exclusions] --> G
    P[policy and blocks] --> G
    G --> S[Explicit selection or leased quote]
    S --> V[Revalidate inside write transaction]
    U[Manual wording] --> V
    V --> M[records, evidence, decisions]
    M --> F[memory_search]
    F --> A[memory_visible and source checks]
    G --> A
    A --> B[Memory management]
    A --> D[Permission, pause, confirmation and validity checks]
    D --> W[Bounded context]
```

Privacy restrictions win, then manual corrections, confirmed or explicitly supplied knowledge, direct permitted evidence, automatic proposals and finally model interpretations. An unconfirmed quote has no right to supply facts. The store never resolves two conflicting personal claims by guessing. Corrected records sort first in permitted context. Adding a source-backed manual interpretation cancels outstanding proposals for those sources. An independent manual assertion may disagree with some other record. No semantic conflict detector or identity merger is present.

## Store and clocks

[JournalStore](../Sources/Storage/JournalStore.swift) sets foreign keys, WAL, in-memory temporary query storage, full sync and the single-connection lock. After earlier migrations, [MemoryStoreSchema](../Sources/Memory/MemoryStoreSchema.swift) runs the v4 to v5 DDL and [task history](../Sources/Reminders/ReminderStore.swift) in one transaction. The version marker moves last. Opening a newer unknown schema fails. [Integrity checks](../Tests/MemoryIntegrity/run.sh) compile the prior source, force rollback and terminate a real writer mid-transaction.

| Data | Semantics |
|---|---|
| entries.memory_revision / memory_epoch | Revision starts at 1 at upgrade or insertion. A material text, kind or capture-time change advances it. The original recording transcript is never a second memory input. Only current live captures receive the live epoch. |
| memory_records | UUID, epoch, version, wording, event description, optional validity interval, learned and modified times, method, algorithm revision, confirmed and corrected flags. Methods are manual, selected evidence and experimental quote, all version 1. No model confidence score is implied. |
| memory_versions | Action, version and transaction time for creation, edits, corrections and confirmations. No retained copies of superseded text. This is a decision history, not a time machine for reconstructing deleted wording. |
| memory_evidence | Many-to-many edges to entry UUID, source type and exact revision. The passage is the entire current displayed entry. No detached cached quote. Source edits, deletion or exclusion remove *every* dependent record, including a user's linked wording, plus links, versions and jobs. |
| memory_search | External-content FTS5 on memory wording and event. Triggers maintain postings. Rebuild reads surviving records only. Management results join the policy views, even after a rebuild. |
| memory_policy, memory_blocks | Vault-local singleton with consent, pause, history, epoch, reset time, automatic cutoff and salt. Blocks keep the requested phrase and folded key for display and matching. |
| memory_suppressions, memory_source_veto | Scoped or global salted digests and source identifiers for durable user decisions. These are privacy restrictions retained through reset. |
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
| Exclude | Use the journal's existing review exclusion. Linked memories disappear. Re-inclusion does not restore them. Ordinary Journal access, tasks and independently logged moods remain. |
| Block person or topic | Hide matching entries, their interpretations and matching wording or event fields. Unblocking may make these visible again. No inferred person identity. |
| Pause or revoke | Cancel pending work. Management remains available. Context returns nothing. Revoking retrospective access hides old links. |
| Reset | Delete manual and derived rows, versions, edges and jobs, invalidate FTS, increment epoch and revoke retrospective consent transactionally. Keep policy restrictions, entries, audio settings, reviews, moods, ordinary search and reminders. |

Delete, forget, reject and correction conservatively discard other unconfirmed quotes and prevent automatic use of **all** earlier sources. The user can still deliberately select a permitted entry. Matching folds case, accents and width, skipping punctuation and whitespace. This can overblock substrings and miss nicknames, other scripts and fresh paraphrases. Digests are suppression aids, not anonymous identifiers. Neither a digest nor a phrase rule can establish conceptual erasure. A manual copy made without links has no discoverable source dependency.

After reset an entry needs both the current epoch and a capture timestamp newer than reset unless the user explicitly allows older history. Prior imported rows default to epoch zero. Import code must preserve that default and never use the live text-capture API. A voice recording uses recording time even when saved later. Old edits and delayed transcripts keep the capture boundary. There is no general importer in this build.

The only work executor is a store-level verbatim quote experiment. It checks eligibility at queue and claim, then consumes the matching lease and rechecks epoch, revision, exact bytes, permission, blocks and vetoes in the commit transaction. Journal passages cannot grant permission, dispatch tools or cause notifications. The UI does not run a background extraction scheduler. The analysis API is memoryContext, never the ordinary list or management API. The separate [fictional laboratory](memory-evaluation.md) has no connection to a user vault.

## Storage limits and future integration

The Lab bundle uses a separate login-keychain service, application support directory, notification namespace and AES-256 APFS image. The standalone tests use temporary fictional stores. SQLite files, WAL, shared memory, FTS, audio and staging for the real app live on the mounted volume. The local speech process runs with network denied and the volume as its working and temporary directory. See [vault limitations](privacy.md). The app disables restoration and Writing Tools in memory editors. Treat all journal text as data.

Forgetting here is at the application level. [FTS5 secure-delete](https://www.sqlite.org/fts5.html#the_secure_delete_configuration_option) is enabled for memory postings. This does not purge all SQLite free pages, [WAL frames](https://www.sqlite.org/wal.html), filesystem copies, snapshots, swap, application memory or backups. [In-memory temporary query storage](https://www.sqlite.org/tempfiles.html) does not eliminate transaction sidecars. No claim of forensic sanitization is made.

Future entities, relationship edges, embeddings, reflection caches, goals and encouragement requests must inherit the source set, revision and epoch, require policy rechecks on every path and invalidate when *any* dependency is lost. Their reset migrations must remove indexes and cancel only derived notifications. None of those subsystems persist data in this release. Keep model adapters behind [offline protocols](../Tests/MemoryPerformance/ModelProtocols.swift). Require provenance and distribution review before installing a model. For Android, reuse the SQLite semantics and fixture corpus, implement platform-specific encrypted storage, hardware-backed key access, scheduling and accessibility. Port the normalization and time-boundary tests before sharing data. No synchronization is implemented.
