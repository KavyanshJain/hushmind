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

There are 429 distinct generated scenario instances and 5,148 distinct generated question IDs across the four seeds, before adding the challenge. Larger fixtures with seed 5843 extend the labelled histories from smaller fixtures and share question IDs. Additions to background text change the distractor corpus, so scaling repeats measure behaviour under greater volume. The compact output reports distinct supplied fact records, the subset of distinct background distractor facts and the number of questions executed in each run. Distinct fact fields include entity, predicate, value, state and validity dates. Repeated evidence for one fact is counted once. A superseded assertion and its correction are distinct records.

The development and validation seeds have separate fictional identities and project names. The two held-out settings are disjoint from these and from each other. Validation and held-out question frames differ, and held-out passages use their own writing frames. Context assignment is seeded separately from question phrasing. Generated scenarios still share an underlying goal and correction structure. Repeated instances within a template family are correlated. The independent challenge tests several different story structures with a much smaller sample. Early plumbing smoke runs exercised 36 queries from a predecessor of seed 5843 and the 35 challenge questions. Performance logs were read to confirm those runs completed. The challenge did not guide any algorithm or parameter changes, and final selection uses validation. The current smoke profile uses the reserved preflight seed 7619 and skips both held-out and challenge data.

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

The baselines and all eligible finalist parameters are chosen before held-out execution. The validation score uses 75% language-balanced evidence coverage at ten, 15% completion of multi-entry evidence groups and 10% correct abstention on unanswerable queries. Candidates must have Recall@10 of at least 50%, zero observed private passages and zero observed superseded corrections. Up to two highest scoring candidates and the strongest eligible text-only configuration without supplied facts advance, with warm p95 and then configuration name breaking score ties. Pure aliases, the journal reference, BM25, structured retrieval, fusion and selected metadata arms always run at every scale. All 36 configurations are retained in the validation table even when they do not advance.

Supplied dates, entity names and predicates are annotated query inputs that the lab does not infer from prose. Most generated temporal questions also show their broader date bounds in the text. Those bounds are calculated from a fictional project planning horizon and do not use the exact date of the expected passage. Metadata and date-window arms are withheld from finalist selection. Supplied facts, aliases and links are seeded from the fixture rather than extracted from journal text. Labels track the evidence lifecycle and can give structured arms coverage unavailable to the text-only runs. Any measured effect from supplied structure is conditional on its availability and quality. Extraction accuracy is evaluated separately using the app's rule-based extractor.

## Metrics and denominators

The aggregate JSON declares `quality_columns` and records compact ordered rows for all queries, each language, each category and each language/category intersection. Each row includes its denominators and failure counts. A field with no applicable denominator is emitted as null for ratios. Cutoffs are 1, 5, 10 and 20.

| Measure | Calculation |
|:---|:---|
| Recall@K and Precision@K | On answerable questions, macro-average relevant passages in the first K divided by available relevant passages or K, respectively. A short result list contributes zero for missing results. |
| MRR and nDCG@10 | Mean inverse first relevant rank and mean binary discounted gain normalised by ideal gain. Unretrieved gold passages contribute zero. |
| Evidence coverage@10 | Mean fraction of gold evidence groups represented in the first ten across answerable questions. |
| Multi-entry completeness@10 | Questions with at least two groups where every group is represented, divided by multi-entry questions. |
| Evidence attribution precision@10 | Relevant IDs across the first ten divided by returned IDs across answerable questions. Report alongside the raw counts `attribution_relevant_10`, `attribution_returned_10`, `answers_supported_10` and recall to expose coverage loss. |
| Exact hit rate@10 | Exact queries with any relevant evidence in the first ten divided by exact queries. The displayed Wilson 95% intervals describe binomial uncertainty and do not account for shared synthetic frames. |
| Temporal, completion and contradiction | Questions in the respective category whose first passage is relevant, divided by labelled questions in that category. These are retrieval measures. Completion extraction precision and recall require separate extractor outputs. |
| Abstention and unsupported retrieval | Correct abstention is zero results on an unanswerable question. Divide by unanswerable questions for sensitivity, or add answerable queries with any returned result and divide by all queries for answerability classification accuracy. `answered_without_gold` counts nonempty rankings with no known relevant evidence. The runner does not produce an answer. |
| Obsolete, correction and identity mistakes | Count known forbidden active results on current-preference questions, known forbidden superseded results on correction questions and known forbidden identity results on collision questions. Query counts are separate denominators. |
| Privacy leakage and duplicates | Count returned forgotten, excluded, pre-reset or deleted IDs across all questions. Privacy probe questions and duplicate returned IDs are counted separately. |

Use denominators when comparing weak categories or small samples. Known forbidden results are sampled distractors. Relevant results outside the gold set may lower measured precision even when they would be useful to a reader.

## Reproduction and hardware

Run from the repository root with Python 3.9 or later and an FTS5-enabled SQLite. Each dataset runs sequentially. Keep other benchmarks and builds idle when collecting comparative timings.

```sh
PYTHONDONTWRITEBYTECODE=1 python3 Tests/MemoryLab/run.py --profile smoke --output .build/memory-lab-smoke
PYTHONDONTWRITEBYTECODE=1 python3 Tests/MemoryLab/run.py --profile full --output .build/memory-lab-evaluation
```

Append `--resume` to the same command to keep completed datasets from a checkpoint with the same fixture, benchmark source and environment. The full run writes `full.json`, `full-comparison.md` and `full-heldout.svg`. The runner checks in no generated data. It creates each fictional SQLite database in a temporary subdirectory of the requested output and removes this directory when its dataset completes normally. The aggregate contains counts and timings without original passages. The committed results and interpretation are in [the milestone benchmark report](benchmarks/memory-3.2a.md).

The initial local smoke run used an Apple M5 with 16 GiB of RAM, arm64 macOS 27.2.1, Python 3.9.6 and SQLite 3.54.0. Each result file records the measured environment and input SHA-256 hash. Configuration uses one worker and SQLite WAL with full synchronous transactions. Warm query p50, p95 and p99 cover SQL, matching and reranking after a five-query warmup. Fresh samples measure the first query after opening each of twelve separate SQLite connections. The operating system page cache is shared across those connections. Process CPU time and wall time estimate CPU utilisation of one core. Process peak RSS is a high-water mark for the entire runner, including Python fixture generation and prior stages in that process. It is not a measurement of app memory or the added cost of a single algorithm. Energy is unmeasured.

Index timing and size cover raw text, normalised text, structured facts and relationship tables. The output separates build and storage components where SQLite provides `dbstat`. Incremental append, correction and removal use one fictional transaction each. The check also rebuilds all FTS indexes and confirms that stale test tokens remain absent and SQLite's quick integrity check passes. It is an index lifecycle probe, separate from the production storage, stale-job and app interaction verification.

## Interpretation limits

The harness measures standalone fictional retrieval. App launch, Moodlets interactions, query latency during actual transcription, Swift persistence migrations and privacy handling are measured separately through their normal entry points. Privacy cases here are prefiltered at index population using an allow-list over fixture states. Superseded assertions are also removed before ranking. Zero leakage or reversals here measures the application of those labels. Ranking must still cope with active distractors, and can miss a correction entirely. The fictional index lifecycle separately exercises removal from an already-populated index. Production forgetting, filtering transitively referenced sources and rejecting in-flight work after reset rely on independent app and persistence tests.

Synthetic wording, scripted aliases, shared story structures and repeated background fragments limit generalisation. The corpus deliberately introduces two language groups, tense and spelling variation, while natural Romanized Hinglish has broader grammar and expression. The generated paraphrase questions keep a recognisable subject anchor. The challenge includes harder language and identity cases, but its sample is small. Larger scale samples preserve broad coverage by category without increasing independent scenarios. No embedding, semantic reranking, generative answer, extraction-at-scale or consolidation quality has been established by these runs.
