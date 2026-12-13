# Hushmind Lab memory evaluation

## Fixture design

[The generator](../Tests/MemoryLab/dataset.py) builds fictional journal histories in English and Romanized Hinglish. Seeded character, setting and project pools generate histories from 2017 through 2026. Recording dates vary by person and include short bursts, month-scale gaps, changes of preference, repeated events and retrospective entries. Background passages have approximately one to twelve short paragraphs and include mixed feelings, recovery, routines, family, travel, spending, cancelled plans and distractions. Labelled scenario contexts cover student, professional, freelance, creative, learning, job search, family, friendship, travel, exercise, savings and household routines. Validation and held-out corpora use separate background prose pools. About one in 83 background entries contains an unrelated labelled event with overlapping project vocabulary, increasing the structured distractor pool as the journal grows. Original Romanized passages are retained as written. Variations include uncertain future plans, negation, tense, mistaken claims, changed choices, shorthand project names, misspellings and code-switching.

Each generated scenario has twelve passages and twelve questions. Questions cover literal lookup, paraphrase, temporal preferences, ambiguous or revised completion, partial progress, multi-entry evidence, correction, uncertainty, third-party statements, identity collisions and unsupported answers. Every scenario includes one suppressed passage, with forgotten, excluded, pre-reset and deleted cases rotated across languages. An erroneous completion assertion is superseded. An independently authored set of 35 questions against 35 entries supplements the generated histories. Its [source](../Tests/MemoryLab/challenge.json) provides inspectable passages, answers, relevant evidence, known distractors and any retrieval input fields. It runs only after validation and synthetic held-out tests.

The generator assigns expected answers and evidence from its authored story events before any retrieval runs. Gold groups express required facts. Multiple passages within one group are alternatives, as when a contemporary entry and a later reflection both support the same outcome. Multiple groups require evidence for each distinct event. An empty relevant set means the corpus contains no supported answer. Known tempting mistakes can be listed as forbidden evidence. The runner scores passage IDs. It keeps reference answer text available to inspect the fixture.

## Splits and evaluation schedule

| Split | Seed | Generated entries per run | Generated questions | Questions executed |
|:---|---:|:---|:---|:---|
| Development | 3091 | 300 | 156 | All |
| Validation | 1741 | 3,000 | 1,632 | All |
| Held-out scaling | 5843 | 300, 3,000, 15,000, 50,000, 100,000 | 156, 1,632, 1,728, 1,728, 1,728 | All through 3,000, then the same 240 questions stratified by language and category |
| Held-out second seed | 9427 | 3,000 | 1,632 | All |
| Independent challenge | — | 35 | 35 | All |

The schedule contains 429 generated story instances and 5,148 generated question IDs across four seeds. The stories share one authored project-progress and correction structure. Twelve themed contexts, completed and abandoned outcome branches, four privacy states and different prose vary that structure. The runner reports exact distinct question text separately from question IDs. Exact wording, template slots and independent scenarios are different units. A template slot identifies a writing style, language and question position within the structure. Some slots share phrasing. No story-family labels were authored for the independent challenge, so its structural diversity count is unspecified.

Larger fixtures with seed 5843 extend the labelled histories from smaller fixtures and share question IDs. Additions to background text change the distractor corpus, so scaling repeats measure behaviour under greater volume. The corrected report counts repeated executions and distinct executed IDs across the schedule, before any multiplication by retrieval variants. The compact output reports distinct supplied fact records, the subset of distinct background distractor facts and the number of questions executed in each run. Distinct fact fields include entity, predicate, value, state and validity dates. Repeated evidence for one fact is counted once. A superseded assertion and its correction are distinct records.

The development and validation seeds have separate fictional identities and project names. The two held-out settings are disjoint from these and from each other. Validation and held-out question frames differ, and held-out passages use their own writing frames. Context assignment is seeded separately from question phrasing. Generated scenarios still share an underlying goal and correction structure. Repeated instances within a template family are correlated. The independent challenge tests several different story structures with a much smaller sample. Early plumbing smoke runs exercised 36 queries from a predecessor of seed 5843 and the 35 challenge questions. Performance logs were read to confirm those runs completed. The challenge did not guide any algorithm or parameter changes, and final selection uses validation. The smoke profile uses the reserved preflight seed 7619 and skips both held-out and challenge data. The 3.2A.1 corrections use separately written metric regression cases and replays of already-reviewed data. The unchanged challenge is an independent-authorship comparator for this maintenance round. The next untouched evaluation split remains separate.

## Retrieval configurations

[The configuration registry](../Tests/MemoryLab/retrieval.py) and [the frozen split runner](../Tests/MemoryLab/run.py) define the 36 validation comparisons. The following arms serve different purposes.

| Purpose | Configurations |
|:---|:---|
| Search references | `journal_reference` reproduces the text-only Swift journal query expression and newest-first order in Python and SQLite using the fictional text column. `exact` matches the entire query phrase and `fts_recency` uses FTS terms with capture-date ordering. |
| Independent lexical changes | `bm25`, `field_bm25`, `normalization`, `phrase`, `prefix`, `temporal`, `recency` and `aliases` vary one component around BM25. The temporal arm takes a supplied capture-date window. The recency arm always favours recent results. |
| Structured arms | `structured` applies BM25 to supplied facts. `structured_metadata` additionally uses supplied exact entity and predicate, validity dates and capture bounds when available. `structured_boost` boosts text results that have a supplied fact record. |
| Fusion and search combinations | `fusion_raw`, `fusion`, `fusion_diversity`, `fusion_graph`, `fusion_metadata`, `lightweight`, `combined_text`, `combined` and `combined_graph` compare independent top lists and bounded post-processing. `lightweight` uses normalisation, aliases and lexical abstention without structured facts. `combined_text` removes the supplied date window from `combined` and serves as its window ablation. |
| Controlled component removal | `ablate_normalization`, `ablate_aliases`, `ablate_fusion`, `ablate_diversity` and `ablate_abstention` each remove one component from `combined`. |
| Parameter sweeps | `sweep_title_weight_*` compares weights 1.6 and 4.0 against 1.0, `sweep_pool_*` compares 20 and 40 candidates against 25, `sweep_limit_*` returns 5 or 10 results against 20, and `sweep_recency_*` compares weights 0.10 and 0.25 against zero. |

Reciprocal rank fusion sums `1 / (40 + rank)` for a passage in each ranked list. Greedy diversity subtracts the maximum Jaccard similarity to the already selected passages from each candidate's rank-based relevance, with coefficient 0.28. It considers at most 30 candidates. Relationship expansion looks one hop from up to four seeds, checks at most two permitted neighbours per seed and gives a rank-dependent bonus. The lightweight abstention gate checks token overlap or equivalent aliases in the first three passages against a fixed threshold of 0.44. All these mechanisms are model-free.

The baselines and all eligible finalist parameters are chosen before held-out execution. The validation score uses 75% language-balanced evidence coverage at ten, 15% completion of multi-entry evidence groups and 10% correct abstention on unanswerable queries. Candidates must have Recall@10 of at least 50%, zero observed private passages and zero observed superseded corrections. Up to two highest scoring candidates and the strongest eligible configuration without supplied passage facts advance, with warm p95 and then configuration name breaking score ties. Pure aliases, the journal reference, BM25, structured retrieval, fusion and selected metadata arms always run at every scale. All 36 configurations are retained in the validation table even when they do not advance.

Supplied dates, entity names and predicates are annotated query inputs that the lab does not infer from prose. Most generated temporal questions also show their broader date bounds in the text. Those bounds are calculated from a fictional project planning horizon and do not use the exact date of the expected passage. Metadata and date-window arms are withheld from finalist selection. Supplied facts, aliases and links are seeded from the fixture rather than extracted from journal text. Labels track the evidence lifecycle and can give structured arms coverage unavailable to the text-only runs. Any measured effect from supplied structure is conditional on its availability and quality. Extraction accuracy is evaluated separately using the app's rule-based extractor.

Every arm starts from an index prefiltered by the fixture's privacy and supersession labels. The per-variant `input_provenance` adds a marker for each supplied alias dictionary, passage fact set, passage link set, query date range or query entity and predicate. An arm with any of these extra inputs is flagged as oracle-assisted, even if its only visible question input is text. BM25 and the Journal reference are lexical controls over that same prefiltered corpus. No arm accepts automatically extracted metadata or measures an end-to-end extraction and retrieval pipeline. Timing and quality are for fictional permitted-passage lookup.

## Metrics and denominators

Metric definition version 2 separates candidate retrieval, context selection and answer generation. The aggregate JSON declares `quality_columns` and `selection_columns` and uses ordered rows for all queries, each language, each category and each language/category intersection. Raw counts retain denominators and diagnostics. Ratios with a zero denominator are null. The [corrected report](benchmarks/metrics-3.2a.1.md) preserves the [version 1 aggregate](benchmarks/full.json), converts compatible measures without changing values and records targeted replays for the new measurements.

### Candidate retrieval

The v2 runner records the candidate ranking before the overlap gate. It also preserves separate `gated_output_quality` rows so gated results can be compared with version 1 and its frozen validation rule. Candidate quality at K uses the first K raw positions. Only the first occurrence of a relevant ID earns gain. A duplicate consumes its position, and a short list contributes zero for missing positions to fixed-budget Precision@K.

| Measure | Calculation |
|:---|:---|
| Recall@1/5/10/20 | Macro mean over answerable questions of unique relevant IDs retrieved at K divided by the number of labelled relevant IDs. Alternative passages each count in this denominator. |
| Precision@1/5/10/20 | Macro mean over answerable questions of unique relevant IDs at K divided by K. Includes unused budget on short lists. |
| MRR and nDCG@10 | Mean reciprocal rank of the first relevant ID over the whole returned ranking and mean binary discounted gain through rank ten divided by ideal gain. Missing gold and repetitions earn zero gain. |
| Evidence group coverage@10 | Mean fraction of gold groups represented in the first ten on answerable questions. Any eligible labelled alternative can cover its group. |
| Multi-entry completeness@10 | Questions with every required group represented divided by answerable questions with two or more groups. |
| Returned candidate relevance@10 | Across answerable questions, divide unique relevant top-ten IDs summed per question by actual candidate positions. `relevant_candidate_ids_10`, `candidate_positions_10` and `any_gold_10` show the source counts and number of queries with some gold. A short result list contributes its actual length. |
| Exact hit rate and category first hits | Exact hit rate@10 uses any exact-lookup gold in ten. Temporal, completion and contradiction first-hit scores use the first relevant passage and the appropriate category denominator. The exact-hit Wilson interval assumes binomial trials and does not capture correlations among generated templates. |
| Unsupported ranking and empty retrieval | `unanswerable_nonempty` counts unanswerable queries receiving candidates; `nonempty_without_gold` also includes nonempty rankings that miss every gold ID on answerable queries. `empty_on_unanswerable` tests retrieval behaviour only. |
| Known obsolete and wrong-person hits | Count unique explicitly typed distractors in a query's whole returned ranking. Query counts describe the labelled denominator. The separate compatibility fields `current_forbidden_active_hits` and `identity_forbidden_hits` preserve the old mixed counters. These ranking diagnostics do not measure durable identity resolution or a persistent merge. |
| Privacy, supersession and duplicates | Count unique forbidden, private (forgotten, excluded, deleted or pre-reset) and superseded candidate IDs per query, and count repeated positions separately. A passage that is no longer eligible cannot contribute evidence support. |

In the principal 3,000-entry held-out run, aliases retrieved every labelled relevant passage@10. The 1,904 relevant IDs fill 14% of 13,600 positions across 1,360 answerable questions. With ten passages returned for every answerable question, 14% is the ceiling for this corpus and its labels. A higher fraction under a smaller or shorter context budget would answer a different question. The 98% evidence-attribution target concerns factual support for claims presented to the user and remains unevaluated.

### Selected context

The offline probe takes the first ten candidates. Pass-through forwards all ten or the available shorter list. The old lexical overlap gate can withhold the whole list and otherwise forwards those same positions. These policies use no gold at selection time. They exercise the metric interface and quantify filtering loss. Passage-level selection, interpretation and the reader belong to later stages.

| Measure | Calculation |
|:---|:---|
| Selected context precision | Selected distinct relevant IDs divided by selected positions, micro-averaged over all questions including unanswerable ones. Duplicate relevant positions add no gain. |
| Selected context recall | Macro mean of selected distinct relevant IDs divided by labelled relevant IDs across answerable questions. |
| Relevant evidence retained | Selected distinct relevant IDs divided by distinct relevant IDs present in the ten candidate slots, summed per query. This separates ranking misses from losses during filtering. |
| Irrelevant evidence supplied | Number of selected positions outside the eligible gold set, including all selected evidence for unanswerable questions. Duplicate positions and forbidden, private and superseded IDs are tracked separately. |
| Evidence sufficiency | Count and rate of answerable queries for which every required evidence group has a selected alternative. Also count strictly partial coverage. One good passage alone is insufficient for a multi-group question. |
| Coverage versus abstention | Fraction of all queries with nonempty context, plus empty and nonempty counts for unanswerable queries. Pair with evidence sufficiency, because a nonempty list can still lack all required support. |

### Future generated answers

All answer metrics are null in version 2. A future local reader and independently adjudicated outputs are prerequisites. Score factual correctness per atomic claim, citation precision per claim-to-source link and citation completeness per evidence-requiring claim. Track unsupported claims lacking adequate current evidence, contradictions of authoritative evidence and correct abstention on independently judged unsupported prompts. Score emotional and historical accuracy on applicable claims using source-specific annotations, user corrections and the requested time bounds. Missing journal days provide no evidence of emotional state. Evidence-group coverage helps diagnose the context a reader could use.

Use counts when comparing weak categories or small samples. Known forbidden passages are sampled distractors. Relevant results outside the labelled gold set can lower measured precision.

## Reproduction and hardware

Run from the repository root with Python 3.9 or later and an FTS5-enabled SQLite. Each dataset runs sequentially. Keep other benchmarks and builds idle when collecting comparative timings.

```sh
python3 -B -m unittest discover -s Tests/MemoryLab
python3 -B Tests/MemoryLab/reconcile.py --historical docs/benchmarks/full.json --output .build/metrics-3.2a.1
python3 -B Tests/MemoryLab/run.py --profile smoke --output .build/memory-lab-smoke-v2
python3 -B Tests/MemoryLab/run.py --profile full --output .build/memory-lab-evaluation-v2
```

Append `--resume` to the same command to keep completed datasets from a checkpoint with the same fixture, benchmark source and environment. The full run writes `full.json`, `full-comparison.md` and `full-heldout.svg` in the specified directory under the v2 schema. To reproduce the original report schema, use the benchmark runner at reviewed 3.2A commit `1593fb3d5e3b5483228bdef133386719950370e1` in a separate checkout. The targeted `reconcile.py` run does not retime comparisons, changes no fixtures and emits only aggregates. The runner checks in no generated journal data. It creates each fictional SQLite database in a temporary subdirectory of the requested output and removes this directory when its dataset completes normally. The aggregate contains counts and timings without original passages. The committed results and interpretation are in [the milestone benchmark report](benchmarks/memory-3.2a.md).

The initial local smoke run used an Apple M5 with 16 GiB of RAM, arm64 macOS 27.2.1, Python 3.9.6 and SQLite 3.54.0. Each result file records the measured environment and input SHA-256 hash. Configuration uses one worker and SQLite WAL with full synchronous transactions. Warm query p50, p95 and p99 cover SQL, matching and reranking after a five-query warmup. Fresh samples measure the first query after opening each of twelve separate SQLite connections. The operating system page cache is shared across those connections. Process CPU time and wall time estimate CPU utilisation of one core. Process peak RSS is a high-water mark for the entire runner, including Python fixture generation and prior stages in that process. It is not a measurement of app memory or the added cost of a single algorithm. Energy is unmeasured.

Index timing and size cover raw text, normalised text, structured facts and relationship tables. The output separates build and storage components where SQLite provides `dbstat`. Incremental append, correction and removal use one fictional transaction each. The check also rebuilds all FTS indexes and confirms that stale test tokens remain absent and SQLite's quick integrity check passes. It is an index lifecycle probe, separate from the production storage, stale-job and app interaction verification.

## Interpretation limits

The harness measures standalone fictional retrieval. App launch, Moodlets interactions, query latency during actual transcription, Swift persistence migrations and privacy handling are measured separately through their normal entry points. Privacy cases here are prefiltered at index population using an allow-list over fixture states. Superseded assertions are also removed before ranking. Zero leakage or reversals here measures the application of those labels. Ranking must still cope with active distractors, and can miss a correction entirely. The fictional index lifecycle separately exercises removal from an already-populated index. Production forgetting, filtering transitively referenced sources and rejecting in-flight work after reset rely on independent app and persistence tests.

Synthetic wording, scripted aliases, shared story structures and repeated background fragments limit generalisation. The corpus deliberately introduces two language groups, tense and spelling variation, while natural Romanized Hinglish has broader grammar and expression. The generated paraphrase questions keep a recognisable subject anchor. The challenge includes harder language and identity cases, but its sample is small. Larger scale samples preserve broad coverage by category without increasing independent scenarios. No embedding, semantic reranking, generative answer, extraction-at-scale or consolidation quality has been established by these runs.
