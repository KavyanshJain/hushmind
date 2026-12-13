# 3.2A measurements and decisions

**Keep manual, source-linked Memory in the Lab. No retrieval configuration is ready to answer personal questions automatically.** The strongest lightweight candidate found all the labelled passages at ten on both 3,000-entry held-out histories. On one of them, only 34.2% of first results were relevant, and it returned results for every unsupported question.

[Methods and commands](../memory-evaluation.md) · [All comparisons](full-comparison.md) · [Aggregate data and denominators](full.json) · [Research decisions](../memory-research.md) · [App and isolation checks](../milestone-3.2a.md)

![Held-out retrieval comparison](full-heldout.svg)

## Which results carry over

Apple M5, 16 GiB, arm64 macOS 27.2.1. The sequential Python 3.9.6 and SQLite 3.54.0 run at checkpoint 39ec190 was recovered with matching inputs and environment. Nine datasets finished. The 36 validation configurations ran on seed 1741 before testing finalists. SQL ranking, the Swift store, actual ReviewAnalysis rules and the separately identified release QA app are four different measurements. No model was installed or used for retrieval.

Four seeds produced 429 distinct story instances with 5,148 generated question IDs across shared templates. The development set used 13 stories and 132 distinct labelled facts, validation and the second held-out set each used 136 stories and 1,377 facts. The first held-out family grew to 144 stories and 2,595 facts including 1,155 background facts. Larger runs reuse earlier IDs. Each large run selected the same stratified 240 of 1,728 questions. The separate 35-entry challenge has 35 questions, 28 answerable, 5 supplied structured facts and no alias dictionary. Facts count distinct labelled tuples within a fixture. These are correlated examples. See the [split disclosure](../memory-evaluation.md#splits-and-evaluation-schedule) for early harness smoke exposure.

## Passage quality

Held-out 5843, 3,000 entries. 1,360 answerable and 272 unanswerable. Recall measures the fraction of relevant passages found. Precision uses the full cutoff as denominator. Percentages below except MRR and nDCG. The temporal filter receives bounds. Metadata also gets explicit entity, predicate and validity information where available. Fusion uses supplied structures. The journal reference emulates the ordinary query syntax and newest-first order over eligible fixture text only.

| Ranker | R@1 | R@5 | R@10 | R@20 | P@1 | P@10 | MRR | nDCG@10 | Temporal first /272 | Completion first /136 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| BM25 | 26.8 | 63.9 | 86.9 | 88.4 | 31.2 | 10.4 | .487 | .554 | 68 | 16 |
| BM25 + aliases | 28.3 | 77.5 | 100 | 100 | 34.2 | 14 | .532 | .636 | 68 | 57 |
| BM25 + date window | 35.6 | 66.5 | 90.7 | 94.7 | 40.4 | 11.5 | .568 | .627 | 169 | 30 |
| Structured + metadata | 40.1 | 70 | 80 | 100 | 52.6 | 12 | .614 | .640 | 272 | 136 |
| Rank fusion | 14.7 | 79.2 | 100 | 100 | 19.1 | 14 | .492 | .613 | 125 | 0 |
| Fusion + diversity | 14.7 | 75.0 | 100 | 100 | 19.1 | 14 | .491 | .610 | 125 | 0 |
| Combined with overlap gate | 10 | 37.7 | 50 | 50 | 10 | 5 | .250 | .311 | 0 | 0 |

- **Exact retrieval** met the 98% target in this sample. BM25 and aliases each hit 136/136, Wilson 95% interval 97.25–100%. Aliases hit 16/16 at 100k and 2/2 on the challenge. Small samples and repeated frames limit confidence. The ordinary reference got all 136 exact hits but only 10% overall Recall@10.
- **Attribution** missed 98% as a ranking measure. Aliases returned all 1,904 relevant IDs among 13,600 results at ten on answerable questions. That leaves 11,696 other IDs. Complete multi-entry evidence rose from 0/136 for BM25 to 136/136. Supplied shorthand resolved the missing project links. Seed 9427 also reached 100% recall but first precision was 34.1%.
- **Unsupported retrieval** persisted. Aliases produced 272/1,632 nonempty lists with no relevant ID, including all 272 unsupported queries. BM25 produced 340 such lists and found some evidence at ten for 1,278/1,360 answerable cases. The overlap gate abstained correctly on 136/272 but supported only 680/1,360 at ten. There is no generated-answer error rate.
- **Conflicts and identities** remain unsafe. Aliases placed the correction first 0/136 times, returned 272 known obsolete distractors across 136 current questions and 136 wrong-person hits across 136 identity questions. These are ranking errors without persistent identity merging. No duplicate IDs occurred in 32,640 returned positions. No excluded, forgotten, deleted or pre-reset result appeared. The harness excludes both private and superseded assertions before ranking. Zero reversals on 136 correction probes and zero leakage on 136 privacy probes test that filtering only.

### Languages and independently written cases

| Sample | Answerable EN / Hinglish | BM25 R@10 EN / Hinglish | Aliases R@10 EN / Hinglish | Fusion R@10 EN / Hinglish |
|---|---:|---:|---:|---:|
| 5843 · 3k | 680 / 680 | 86.4 / 87.5% | 100 / 100% | 100 / 100% |
| 5843 · 100k | 80 / 80 | 86.9 / 86.9% | 100 / 98.8% | 99.4 / 100% |
| Challenge | 16 / 12 | 86.5 / 100% | 86.5 / 100% | 89.6 / 100% |

On the challenge BM25 and aliases tied at 92.3% overall and 4/6 complete chains. Fusion reached 94.0% and 5/6. One-hop fusion reached 95.2% and 5/6. All four abstained on 0/7 unsupported cases. Combined achieved 6/7 abstentions but only 42.9% recall and 0/6 chains. Alias retrieval recovered only half the relevant evidence on two challenge paraphrases. Generated paraphrases retain recognizable entities. Semantic recall against the 90% goal remains unmeasured.

### Component decisions after validation

| Test at 3,000 entries | Recall@10 | Interpretation |
|---|---:|---|
| Journal reference, whole phrase, newest-first FTS, BM25 | 10.0%, 0%, 0.8%, 77.2% | Keep literal Journal access separate. Entire questions rarely occur verbatim. Use BM25 for the baseline. |
| Field weights, folding, prefix, phrase boost | 77.2%, 77.2%, 77.2%, 80.6% | No gain from the first three individually. Retest phrases only if useful for independent cases. |
| Date filter, unconditional recency, aliases | 81.9%, 76.1%, 100% | Keep explicit windows and approved aliases as candidates. Reject blanket recency. |
| Supplied facts, facts with metadata, structured boost | 70.5%, 75.5%, 77.6% | Sparse structure misses exact names. Use verified time fields conditionally. |
| Raw fusion, fusion, diversity, links, metadata fusion | 89.0%, 99.0%, 99.7%, 98.8%, 100% | Keep fusion and diversity as comparators. Links reduced complete chains from 129 to 123 of 136. Metadata is an upper-bound experiment. |
| Lightweight gate, combined without window, combined, combined plus links | 60.0%, 58.9%, 58.9%, 56.1% | Reject the fixed overlap gate. It discards necessary context without reliably rejecting unsupported questions. |
| Remove folding, aliases, fusion, diversity, gate in turn | 58.9%, 60.0%, 60.0%, 58.1%, 100% | Gate dominates. Removing it restores 136/136 chains from zero but still yields 0/272 correct abstentions. |

Title weights 1.6 and 4.0 stayed at 58.9%. Pool 20 fell to 58.4%, pool 40 stayed at 58.9%. A five-result limit reduced recall to 53%. Ten kept 58.9%. Recency weights .10 and .25 lowered recall to 58.7% and 58.0%. See [all sweeps including recency](full-comparison.md#validation-1741-3000). No added component earns promotion on this evidence.

## Resource trade-offs

### Standalone retrieval laboratory

Seed 5843. Timing cells give milliseconds. Warm and fresh show median / p95 / p99 for aliases. Fresh uses 12 new connections, excluding connection opening and sharing the system cache. Build and size include all comparison indexes. RSS includes generation and earlier runs. CPU is process time for the warm query batch.

| Entries | Labelled facts | Questions | Build ms | DB MiB | Peak RSS MiB | CPU ms | Warm | Fresh |
|---|---:|---:|---:|---:|---:|---:|---|---|
| 300 | 132 | 156 | 11.9 | 0.50 | 39.6 | 15 | .095 / .139 / .154 | .194 / .233 / .237 |
| 3,000 | 1,377 | 1,632 | 68.8 | 3.80 | 41.4 | 1,204 | .650 / 1.28 / 1.39 | .667 / 1.21 / 1.23 |
| 15,000 | 1,599 | 240 | 472 | 24.64 | 61.8 | 827 | 1.50 / 9.68 / 10.59 | 1.93 / 6.74 / 7.73 |
| 50,000 | 2,018 | 240 | 1,770 | 86.51 | 107.8 | 2,666 | 3.68 / 32.74 / 35.37 | 5.14 / 25.71 / 28.93 |
| 100,000 | 2,595 | 240 | 3,652 | 173.78 | 185.5 | 5,503 | 7.56 / 67.98 / 89.06 | 11.19 / 56.80 / 61.73 |

At 100k, the evidence table including folded text took 2,101 ms and 67.34 MiB. Raw and folded FTS each used 51.45 MiB and took 726 and 720 ms. Supplied facts plus label indexing took 10.7 ms and .574 MiB. Links took .81 ms and .031 MiB. Building the whole fixture consumed 3,617 ms CPU. Warm aliases used 96.9% of one core. Python energy was unmeasured. Retaining both text indexes is expensive for the negligible isolated folding gain.

Incremental append / correction / forgetting took 1.14 / .18 / .15 ms at 50k and 1.30 / .21 / .15 ms at 100k, one transaction each. Full raw / folded / label rebuilds cost 352 / 354 / 2 ms and 753 / 746 / 2.5 ms respectively. All nine datasets passed five index lifecycle checks each. Keep incremental updates and reserve full rebuilds for repair and verification.

At 100k, BM25 / aliases / fusion / fusion with diversity achieved 86.9 / 99.4 / 99.7 / 99.7% Recall@10 with warm p95 of 64.7 / 68.0 / 70.3 / 66.9 ms. All four failed to abstain on all 80 unsupported cases. A small latency difference in one pass cannot establish a durable advantage.

### Swift and SQLite operations

[50k results](native-50k.json) · [100k results](native-100k.json) · [Runner](../../Tests/MemoryPerformance/run.sh)

Optimized native executable, disposable local databases, one confirmed linked memory per 25 entries. These are store operations without the app, vault mount or speech. Retained measurements precede the ordinary Journal paging optimization. That path appears only in the post-reset consistency check, outside timed memory operations. Times are median / p95 / p99 in ms. Reset is a single observation.

| Operation | n per size | 50k entries, 2k memories | 100k entries, 4k memories |
|---|---:|---|---|
| Open and first search | 12 | 5.63 / 6.22 / 6.22 | 10.26 / 10.60 / 10.60 |
| Browse 24 | 100 | .41 / .48 / .55 | .41 / .48 / .52 |
| Permitted context, up to 10 | 100 | 1.70 / 4.87 / 5.06 | 3.70 / 9.22 / 9.41 |
| Evidence picker | 100 | .09 / .11 / .12 | .11 / .14 / .15 |
| Durable write | 100 | .74 / 1.27 / 1.64 | .66 / .91 / 1.73 |
| Correct | 100 | .79 / .96 / 1.33 | .76 / 1.10 / 1.39 |
| Forget | 100 | .79 / 1.23 / 1.60 | .69 / 1.08 / 1.36 |
| Reindex | 5 | 1.30 / 1.42 / 1.42 | 1.99 / 2.19 / 2.19 |
| Reset | 1 | 23.47 | 45.31 |

Bulk linked-memory setup took 10.28 / 20.19 ms. Used database pages rose by 1.25 / 2.53 MiB above 32.39 / 64.73 MiB. The two programs averaged 81.9 / 89.9% of one core over 1.00 / 1.62 seconds including fixture setup. Sampled peak RSS was 23.1 / 24.8 MiB and physical footprint 9.6 / 11.3 MiB at 102 sampling points each. Process energy estimates from macOS were 4.30 / 8.28 J. Sampling can miss peaks. These figures cannot predict battery life or represent full application memory.

## Native application

[Aggregate instrumented results](app-3.2a.json). Optimized QA app, separate encrypted fixtures. Launch from process start to rows and recorder includes opening a sealed 50k journal. The first launch with creation and import took 1,982 ms. Subsequent launches were 693, 666, 693, 712 and 707 ms. Prior numbers are historical references. No stable journal was opened to generate a new control.

| Test | 3.1.1 reference | Lab | Target |
|---|---:|---:|---:|
| Regular launch median | 624 ms | 693.2 ms | <1,000 ms |
| Open Moodlets with 4,080 observations | 81 ms | 88.39 ms | <300 ms |
| Navigate 48 months, p95 | 40 ms | 38.62 ms | <100 ms |
| Moodlets idle, one core | .102% | .040% | Reference only |
| 50k journal search during transcription p95 | 159–167 ms | 99.49 ms | <200 ms |
| Same with concurrent memory work | — | 102.04 ms | <200 ms |
| Standalone all-history page SQLite p95, 100 pages | 1.47 ms | 1.90 ms | Reference only |

Launch, opening and all-history latency increased. The last measure comes from the separate 50k-entry, 8,113-observation Swift fixture. No causal claim from single-run differences. All four stated app thresholds passed.

The first load missed at 294.86 ms p95 across 32 searches. Very frequent prefixes made SQLite process many matches. The new ordinary query checks the newest 512 entries by capture date and row ID for a complete early page. Sparse and older results fall back to the complete search. Tests cover ties, reverse insertion and pagination. The successful runs used the same seven-query mix and repeated 30-minute public speech sample, 25 observed searches each including debounce. Recorded completion took 17.27 / 16.95 seconds. The second run seeded 2,000 memories, completed 138 background write-and-query cycles and rebuilt the index six times. In order, typing p95 was 1.03 / .72 ms over 28 inserts each, scroll p95 .44 / .46 ms (55 / 54), verified typed save 119 / 109 ms, settled idle .171 / .158% of one core. One prior concurrent run lacked a report and one timed out verifying the typed save. The harness now targets its own window. These are workload samples with modest counts, without coverage of every rare search or worst-case date distribution.

## Extraction, privacy and decision gates

[Rule counts](extraction-3.2a.json) · [Swift rule fixture](../../Tests/MemoryPerformance/Extraction.swift) · [Integrity checks](../../Tests/MemoryIntegrity/Checks.swift)

| Actual rules | TP | FP | FN | TN | Completion precision | Recall | Exact quotes |
|---|---:|---:|---:|---:|---:|---:|---:|
| English | 48 | 24 | 24 | 120 | 66.7% | 66.7% | 252/252 |
| Romanized Hinglish | 24 | 24 | 48 | 120 | 50.0% | 33.3% | 228/228 |

The rules missed the 99% precision gate in both languages. Partial work and imagined completion triggered false positives. Each language repeated 18 patterns across 12 objects. The apparent 216 cases per language overstate independent coverage. Verbatim alignment of 480/480 quotations clears 98% for copying only. It gives no guarantee about the meaning or truth of a claim. Keep these rules behind review.

The nine native integrity groups passed. Both injected migration faults left v4 intact. One killed update rolled back. Ten distinct invalidated work scenarios committed zero stale results. A duplicate completion and a pre-claim exclusion were refused. None of four removal cases resurfaced after FTS rebuild. Three older rewordings and three normalized duplicates were barred from automatic work in the applicable cases. Tests rejected a stale permission change and pre-reset work, including older recording, transcript, edit and import paths. Two legacy tasks gained zero fabricated dates, two like-named people kept separate sources, two preference instants and four manually labelled goal periods returned the expected records. These are finite scripted checks. Future paraphrases and forensic erasure are outside their scope.

**Decision.** Retain local integrity controls, BM25 as reference, aliases as a candidate generator, explicit time bounds and incremental maintenance. Keep fusion with and without diversity for experiments where independently verified facts exist. Reject unconditional graph expansion, fixed overlap abstention, automatic completion claims and blanket recency. Defer embeddings, true semantic paraphrase tests, neural reranking, recurrence consolidation and grounded answer generation under the [model protocols](../memory-research.md). No stable promotion.
