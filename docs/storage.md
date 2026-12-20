# Journal storage

Hushmind opens one SQLite connection after its encrypted APFS vault is mounted. The database, its WAL and shared-memory sidecar, the `Staging` directory, and committed `Audio` files live inside that mount. SQLite uses in-memory temporary storage for queries. The timeline and search read SQLite without opening recordings or loading the speech model. The protection of journal files at rest depends on the encrypted vault being sealed.

## Lab schema 10

The contextual upgrade extends memory_progress with a normalized name, an optional explicit alias, an introduction flag and scope. The original kind constraint stays intact. A pause stores activity plus paused scope. An inferred fragment has an inferred scope prefix. Legacy observations keep their earlier labels and links without a new pass over journal text. The new indexes support project, introduction and alias queries. progress_disputes links an earlier observation to an exact denial revision. Deletion cascades or revision and exclusion triggers invalidate dependencies. The permitted views apply the current restrictions at read time. See [Build 13](milestone-3.3b.md).

The populated v9 seed compiles 6303ffb. Denial of the v10 marker and process death at the marker both preserve the pre-upgrade snapshot. Successful retry verifies legacy relationships, a manual note, policy, a pending ordinary job, reset and foreign keys. Rollback is transactional during migration. After successful upgrade a Build 12 application cannot open schema 10.

## Earlier schema 9

[Build 12](milestone-3.3a.md) adds a protected progress consent stamp to entries, a child table of memory records, indexes for event day, project, introductions and identity, and permission-filtered views. No journal rewrite or history scan. The schema marker advances last in the same transaction as earlier upgrades. Existing queued analyses can finish ordinary work without generating progress. The populated Build 11 fixture is compiled from c33060e. Tests/MemoryIntegrity/run.sh checks authorization failure, abrupt writer exit and retry for v4 through v8. Earlier Lab binaries cannot open v9.

## Earlier schema 8

[Observation provenance and pending alert validation](consent-3.2b.2.md) preserve v7 grants, manual decisions and hidden suggestions. The migration uses a single transaction including the version write. After upgrade, older applications cannot reopen the database. Keep prior signed applications and keys. A previous binary alone cannot roll back data.

## Earlier schema 7

The migration adds capture-time history grants, a transactional queue, reading copies, completion counts, inference provenance, task scheduling metadata and per-entry cancellation keys. No live capture flag is assigned to a pre-existing entry. [Workflow](review-analysis.md) and [permissions](consent-3.2b.1.md) describe independent boundaries.

## Earlier schema 6

The v4 and v5 paths converge inside the memory migration transaction. Existing entries remain historical regardless of timestamp. Existing Lab decisions, prior restrictions and the separate task timeline survive. Never stamp an import with the current capture epoch. Draft recovery without provenance also stays historical. Memory management has a distinct manual picker. Its explicit links grant access for the selected record only. See [consent and suppression](consent-3.2a.1.md) and [the store diagram](memory-architecture.md).

## Saves, search, and jobs

- Schema version 1 is installed in one transaction. SQLite uses WAL logging, synchronous commits and full filesystem synchronization. The entry UUID makes saves idempotent and remains stable through edits, transcription and audio expiry.
- The newest-first timeline has a pagination index. FTS5 indexes current saved text and the original. The disposable reading projection uses source tokens. Triggers update the changed entry after a save, edit, transcription or deletion. Search treats user input as literal terms, supports diacritic-insensitive matching and uses a prefix match for the last word.
- Recording save synchronizes the staged WAV, gives it a second name in the vault, and commits the entry and its transcription state together. The original staging name is removed after commit. A crash before commit leaves the staging file available for draft recovery. An interrupted post-commit file removal is retried after reopening.
- A pending recording gets one active lease. On reopen, interrupted leases return to pending. A failed job retains its audio so it can be retried. Pausing releases the lease, and a stale completion cannot change a reclaimed entry. The first completed transcript is stored as the original and preserves a displayed-text edit made while transcription was pending.
- Age-based retention removes completed and audio-only recordings by recording date. Immediate expiry applies after successful transcription. The app’s 30-day, custom, immediate and forever settings determine when it runs. Clear All Recordings removes committed audio explicitly, including failed and pending recordings, and preserves their entries. Deleting an entry removes its search results and schedules removal of its audio.

## Run the storage checks

From the repository root:

```sh
Tests/Storage/run.sh
Tests/Storage/run.sh benchmark
```

The integration check terminates a writer process without closing its SQLite connection, reopens the journal, and verifies the saved text, recording and pending job. It also covers interrupted claims, manual retry, pause and resume, edits before transcription completes, FTS updates and deletion, pagination, and early or immediate retention. It uses synthetic recording bytes to exercise file operations.

### Populate an isolated QA journal

```sh
Tests/Storage/run.sh populate /path/to/new-fixture-directory
```

The command also accepts an empty, writable QA mountpoint. It refuses a directory with existing journal or staging files. Run it before opening that vault in the QA app. For a GUI test that starts from an initialized QA vault, close the QA app and use the generated `Journal.sqlite3` in the isolated vault while it is mounted. Use a QA build with a separate bundle identifier to keep the personal journal and keychain item separate. The fixture database contains only fictional text.

Pass an already-mounted QA directory to `Tests/Storage/run.sh check /path/to/qa-mount` or `Tests/Storage/run.sh benchmark /path/to/qa-mount` to use the vault filesystem. These commands create a unique child directory and remove it on completion.

## 50,000-entry fixture

Measured with the Swift `-O` storage fixture on a MacBook Air with Apple M5, 16 GB unified memory, and macOS 27.2.1. The 50,000 text entries each contain 580–591 UTF-8 bytes in each of their editable and original copies. The SQLite database occupied 144,826,368 bytes.

The query mix covers common terms, combinations, accent-insensitive text, Romanized Hinglish, a prefix, a unique entry and a miss. The fixture used `backend`, `cafe cedar`, `aaj badiya`, `astron`, `fictional entry`, `river draft`, `journalcase043217`, and `zzmissing`. Each page requests up to 50 rows.

| Operation | Samples | p50 | p95 | Max |
| --- | ---: | ---: | ---: | ---: |
| Fresh connection and first timeline page | 12 | 0.63 ms | 0.70 ms | 0.70 ms |
| First search on a fresh connection | 12 | 12.54 ms | 64.96 ms | 64.96 ms |
| Search on a warm connection | 960 | 12.09 ms | 65.59 ms | 70.79 ms |
| Second timeline page on a warm connection | 120 | 0.05 ms | 0.06 ms | 0.06 ms |

Fresh connections still benefited from the operating system’s filesystem cache. These timings cover storage in a local temporary directory. Full app launch through vault unlock and UI readiness, cold disk cache, and UI performance under transcription load require separate measurements.
