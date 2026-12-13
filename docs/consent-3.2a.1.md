# 3.2A.1 · Eligibility and scoped forgetting

The v5 Lab gave a migrated journal entry and the initial policy the same epoch, zero. Its history check therefore admitted the old row before the first reset. A saved date could also cross the automatic cutoff after editing. The old integrity fixture depended on the first behaviour. The sidebar has no automatic extractor or scanner. These issues affected the eligibility mechanism and the explicitly invoked quote experiment.

## Capture and migration

[Schema v6](../Sources/Memory/MemoryStoreSchema.swift) starts the policy at epoch 1 on new and v4 installations. Every entry from v4 has epoch zero. The populated v5 upgrade advances the existing policy and its current records by one epoch. No prior entry receives that new epoch. New tables, indexes, views, policy change and final version marker commit together. The v4 upgrade also includes task history in that transaction.

- Earlier history permission becomes **off**. A v5 permission did not distinguish the initial activation boundary. The existing enabled and paused settings for future captures stay in place. Old quote jobs and leases are discarded. Blocks, exclusions, digests, source vetoes and the previous automatic cutoff survive.
- Manual memories without evidence remain available, including edit history and correction status. Existing links and the user's wording, decisions and revisions remain stored. Because v5 lacks proof of separate per-link consent, such records stay hidden until the user grants history again. The legacy flag is an upgrade warning until reset, not a count of hidden records. Later source changes or exclusions still remove dependents. Re-enabling history can reveal preserved records, but cannot recreate deleted ones.
- [JournalStore](../Sources/Storage/JournalStore.swift) takes an in-memory snapshot tied to this mount, entry UUID, consent revision and suppression barrier. The UI requests it at capture start, before microphone input. The INSERT compares consent inside SQLite. Missing, mismatched, inactive or stale snapshots save successfully with protected epoch zero. A live direct text write obtains its own snapshot. Imports and recovery must omit live credentials and use protected defaults. There is no general importer.
- A permission change or reset increments the consent revision. Pause or a setting change during recording conservatively makes that recording historical. Delayed transcription and later edits retain the original eligibility and suppression stamps. The editor cannot move these boundaries by changing a date. Audio-only expiry leaves transcript, revision and links intact.
- [MemoryStore](../Sources/Memory/MemoryStore.swift) rechecks eligibility in transactions before queueing, claiming, committing and retrieving. Claims are single-use and release on reopen. Exact bytes, source kind and revision must still match. A permitted picker snapshot also carries the consent revision and saving rechecks it. Journal search remains a separate path.

## Eligibility matrix

“Automatic” below means eligible for the storage-level quote experiment. All rows assume an otherwise eligible, nonempty, current displayed revision. There is no periodic scheduler. Context requires enabled, unpaused use, a visible confirmed record, a valid interval and permission for **every** linked source. An existing evidence link independently prevents a duplicate quote.

| Event or state | Automatic evidence | Manual selection and saved records | Context |
|---|---|---|---|
| Fresh installation, before activation | Off. Captures get epoch zero. | Direct manual records and an explicit selection are available. | Empty. |
| Populated v4 upgrade | All old rows require history consent. | Explicit picker available. Existing journal, tasks, moods and audio remain. | No old journal evidence. |
| Populated v5 upgrade | Old jobs cancelled. Every old row needs fresh history consent. Future captures follow retained enabled and pause flags. | Direct records remain. Older dependent records remain stored behind history permission. | Older links withheld. |
| Enable or resume with history off | Current-epoch active captures can qualify. Pre-activation and inactive captures remain protected. | The automatic setting does not gate management. | Confirmed current links and unlinked records only. |
| Pause or disable | Cancel jobs and temporary exceptions. No new jobs. Captures during this period are historical. | Management available. | Empty. |
| Grant earlier history | Active use may read older entries, including previously inactive captures. Other restrictions still apply. | Stored historical links can reappear. | Eligible historical links can now qualify. |
| Withdraw earlier history | Cancel jobs and temporary exceptions. Earlier entries cease qualifying. | Links dependent on that grant become hidden. Separate deliberate selections remain accessible. | No record with any protected dependency. |
| Explicitly choose an individual historical entry | No automatic permission conferred. | Only that memory receives a link to the chosen revision. Available even with automatic use off. | Withheld until the source independently qualifies. |
| Edit an entry or complete transcription | Keep capture stamps. Material changes advance revision and invalidate existing work. | Remove every linked memory on a material source change, including manual grants. | No stale link or quotation. |
| Exclude or delete source | No jobs or exceptions. | Remove all dependent records, even multi-source records. Re-inclusion does not restore them. | No dependent result. |
| Block a phrase, topic or person | Matching entries are ineligible. Cancel matching jobs. | Hide matching wording, event descriptions and evidence. Unblocking can reveal surviving records. | Matching records withheld. |
| Reset all memory | Increment epoch, revoke history, cancel jobs and clear exceptions. Active new captures use the new epoch. | Remove all records, decisions, links and grants. Keep restrictions. Earlier entries remain individually selectable. | Empty until new eligible records exist. |
| Import, recovered staging, missing token, delayed save across consent change | Treat as history, regardless of date. | Explicit picker available after text is ready. | No historical dependency without permission. |

The explicit picker reads only current, unblocked and included entries. A grant references the composite memory/evidence link and expires with it. A separate ordinary source lookup still requires the normal history gate. Source display in management and use in automated context are intentionally different operations.

## Decisions and uncertainty

| Decision | Effect on other work |
|---|---|
| Edit | Replace and confirm wording. Preserve earlier correction status. A wording change suppresses automatic exact replay of the old wording. No broad quarantine. |
| Correct | Confirm a user correction, veto linked sources, suppress old wording and apply the conservative barrier below. |
| Delete | Remove the record, suppress normalized exact replay and apply the barrier. No additional permanent source veto. |
| Reject | Decline and remove a proposal, veto its sources, suppress replay and apply the barrier. |
| Forget | Remove the interpretation and its dependencies, veto linked sources, suppress replay and apply the barrier. Record a distinct restriction reason from rejection. |
| Dismiss | Remove this item and suppress that wording for its linked sources. With no source, use a global digest. |
| Exclude, block and reset | Follow the matrix above. They remain separate decisions. |

The four broad decisions retain salted digests of the former wording, nonempty event description and original source text. They increment a monotonic barrier even if the clock moves backwards. All earlier or unproven sources default to manual-only for new suggestions. Old v5 cutoffs remain enforced, and all migrated inputs from a database with a cutoff also start behind a barrier. New captures inherit the barrier at capture start. Reset and retrospective consent never lower it. Confirmed independent records are not automatically erased by guessing they refer to the same topic.

The user can explicitly mark unrelated pending work at the same decision. The store reads at most 32 pending job or proposal candidates and applies the normal eligibility, veto and digest gates. There is no inferred list of safe people or topics. Preservation requires an exact, eligible revision from that review, the same consent revision and barrier, and a pending job or single-source verbatim proposal. The write checks again after installing the new restrictions. The target sources, matching digests and normalized whole-string containment in either direction are rejected. Ambiguous material without positive user review is quarantined. Invalid exceptions are ignored so forgetting can still complete. The next broad decision requires a fresh review. Permissions changes and reset clear exceptions, pending jobs and any still-unconfirmed preserved proposals. An edit or exclusion invalidates the affected source. Blocks hide existing proposals and discard matching unconfirmed exceptions before revoking their grants.

## Paired fictional comparison

Run `Tests/MemoryIntegrity/suppression.sh` on a quiet Mac. [One authored scenario](../Tests/MemoryIntegrity/Suppression.swift) runs 32 times per arm in disposable stores, sequentially. These are repeated checks and timing samples, not 96 independent histories. The first arm compiles the published v5 sources at `1593fb3`. The next two use the current store. The reviewed arm supplies the fixture author's three correct unrelated choices, simulating a person who reviewed the full passages. [Machine-readable observations](benchmarks/suppression-3.2a.1.json) include ranges and SQLite version. Times cover the action transaction, excluding reading and human review.

| Outcome across 32 repeats | v5 | v6 default | v6 reviewed |
|---|---:|---:|---:|
| Unrelated jobs cancelled by a phrase block / 64 | 64 | 0 | 0 |
| Unrelated jobs cancelled by Forget / 64 | 64 | 64 | 0 |
| Unrelated existing proposals discarded / 32 | 32 | 32 | 0 |
| Unrelated in-flight results committed / 32 | 0 | 0 | 32 |
| Three unrelated pending items missing after reopening / 96 | 96 | 96 | 0 |
| Additional unrelated, unreviewed sources suppressed / 32 | 32 | 32 | 32 |
| Total false-positive suppression after Forget / 128 | 128 | 128 | 32 |
| Forgotten UUID surviving reindex / 32 | 0 | 0 | 0 |
| Related proposals after reopen / 96 | 0 | 0 | 0 |
| Related context results on the friendship query / 32 probes | 0 | 0 | 0 |
| Old original, duplicate or paraphrase accepted after re-consent / 96 | 0 | 0 | 0 |
| Unconfirmed unrelated items retained after permission cycle / 96 | 0 | 0 | 0 |
| Fresh exact replay accepted / 32 | 0 | 0 | 0 |
| **Newly written paraphrase proposed / 32** | **32** | **32** | **32** |
| Block median, ms | 0.239 | 0.293 | 0.260 |
| Forget median, ms | 0.360 | 0.475 | 0.561 |

The false-positive row counts three lost unrelated pending items plus one withheld unreviewed learning note per repeat. Job cancellations and discarded proposals describe the same pending items and must not be added a second time. The default gains coverage for phrase blocks while retaining conservative forgetting. Reviewed exceptions help only when the user can verify independence, with extra work and transaction cost. All three arms admitted a new cross-entry paraphrase as an **unconfirmed suggestion**. The context check is a different probe on the earlier material. It cannot establish semantic forgetting.

[Integrity tests](../Tests/MemoryIntegrity/run.sh) separately compile v4 and v5 fixtures, interrupt both forward migrations and exercise writer death, reopen, stale leases, delayed input, revision invalidation, manual selections, blockers, duplicate wording, prior restrictions and reset. They are storage tests. Native UI checks and larger workloads are tracked separately in the milestone report.

**Planning questions.** An incorrect human approval of an unrelated-looking paraphrase remains possible. Exact normalized matching can overblock unrelated homonyms or an entry with several independent facts. It cannot identify aliases, fresh paraphrases, independent user copies or all contradictions. Decide whether to quarantine all future ambiguous suggestions after forgetting, how much review burden is acceptable and whether revocation should discard more unconfirmed work. Future passage-level dependencies and independent semantic tests need their own review before any scheduler or automatic interpretation is considered.

### Confirmation after review

The [second sequential comparison](benchmarks/suppression-confirmation-3.2a.1.json) repeated the three arms after the event-text and blocked-exception fixes. All outcome counts matched the first run. Median block transactions took 0.247, 0.282 and 0.262 ms in table order. Forget took 0.425, 0.452 and 0.560 ms. These repeats use the same authored scenario. Additional integrity assertions cover old event wording, partial containment and the block, pause, resume and unblock sequence.
