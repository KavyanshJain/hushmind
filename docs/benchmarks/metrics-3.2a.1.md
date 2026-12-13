# 3.2A.1 corrected memory evaluation

Metric definition version 2. The [3.2A aggregate](full.json), [comparison](full-comparison.md) and [benchmark interpretation](memory-3.2a.md) remain the historical record. The [machine-readable correction](metrics-3.2a.1.json) includes all compatible overall rows, old-to-new replay comparisons by stratum, fixture counts and per-arm input provenance. See the [evaluation method](../memory-evaluation.md) for formulas and reproducibility.

## Read the historical measurements under the corrected definitions

Aliases retrieved 1,904 relevant IDs in 13,600 positions across 1,360 answerable questions with 100% Recall@10. With ten positions filled per question and these gold labels, 14.0% is the ceiling on returned candidate relevance@10. The 98% claim-attribution target applies to future generated claims. No claim generation, factual support or citation accuracy was tested.

The rows below preserve the historic output stage, including the overlap gate where configured. Dashes in the obsolete, wrong-person and superseded columns mark diagnostic counts the stored aggregates cannot recover. The historical current-preference count combined two types of active distractors. An identity distractor is a ranking result. Persistent identity merging was outside this experiment.

| Variant | Additional fixture inputs | R@1/5/10/20 | P@1/5/10/20 | MRR / nDCG@10 | Groups@10 | Complete multi@10 | Returned relevance@10 | Obsolete / wrong-person hits | Nonempty on unanswerable | Private / superseded hits |
|:---|:---|:---|:---|:---|---:|---:|---:|---:|---:|---:|
| journal_reference | — | 10.0% / 10.0% / 10.0% / 10.0% | 10.0% / 2.0% / 1.0% / 0.5% | 0.100 / 0.100 | 10.0% | 0/136 | 100.0% (136/136) | — / — | 0/272 | 0 / — |
| bm25 | — | 26.8% / 63.9% / 86.9% / 88.4% | 31.2% / 15.3% / 10.4% / 5.4% | 0.487 / 0.554 | 90.6% | 0/136 | 10.4% (1417/13600) | — / — | 272/272 | 0 / — |
| aliases | alias dictionary | 28.3% / 77.5% / 100.0% / 100.0% | 34.2% / 18.9% / 14.0% / 7.0% | 0.532 / 0.636 | 100.0% | 136/136 | 14.0% (1904/13600) | — / — | 272/272 | 0 / — |
| structured | passage facts | 18.4% / 52.2% / 80.0% / 100.0% | 20.3% / 13.5% / 12.0% / 7.0% | 0.383 / 0.474 | 80.0% | 136/136 | 12.0% (1632/13600) | — / — | 272/272 | 0 / — |
| fusion | alias dictionary, passage facts | 14.7% / 79.2% / 100.0% / 100.0% | 19.1% / 19.4% / 14.0% / 7.0% | 0.492 / 0.613 | 100.0% | 136/136 | 14.0% (1904/13600) | — / — | 272/272 | 0 / — |
| temporal | query date fields | 35.6% / 66.5% / 90.7% / 94.7% | 40.4% / 16.8% / 11.5% / 6.4% | 0.568 / 0.627 | 94.6% | 74/136 | 11.6% (1570/13587) | — / — | 272/272 | 0 / — |
| structured_metadata | passage facts, query date fields, query entity and predicate fields | 40.1% / 70.0% / 80.0% / 100.0% | 52.6% / 22.0% / 12.0% / 7.0% | 0.614 / 0.640 | 80.0% | 136/136 | 18.1% (1632/9041) | — / — | 272/272 | 0 / — |
| fusion_diversity | alias dictionary, passage facts | 14.7% / 75.0% / 100.0% / 100.0% | 19.1% / 18.6% / 14.0% / 7.0% | 0.491 / 0.610 | 100.0% | 136/136 | 14.0% (1904/13600) | — / — | 272/272 | 0 / — |
| normalization | — | 26.8% / 63.9% / 86.9% / 88.4% | 31.2% / 15.3% / 10.4% / 5.4% | 0.487 / 0.554 | 90.6% | 0/136 | 10.4% (1417/13600) | — / — | 272/272 | 0 / — |
| fusion_graph | alias dictionary, passage facts, passage links | 14.7% / 78.2% / 100.0% / 100.0% | 19.1% / 19.9% / 14.0% / 7.0% | 0.475 / 0.599 | 100.0% | 136/136 | 14.0% (1904/13600) | — / — | 272/272 | 0 / — |
| combined | alias dictionary, passage facts, query date fields | 10.0% / 37.7% / 50.0% / 50.0% | 10.0% / 7.5% / 5.0% / 2.5% | 0.250 / 0.311 | 50.0% | 0/136 | 10.0% (680/6798) | — / — | 136/272 | 0 / — |

## Quality-only replays

The unchanged principal fixture and independent challenge were replayed for representative variants. The candidate table scores pre-gate rankings. The selection table uses the first ten candidates as the budget and measures top-ten pass-through or the existing query-level overlap gate. The probe does not perform passage selection within a surviving list. All arms use fixture-labelled visibility and supersession. Additional corpus and query inputs are listed per variant.

### Principal held-out · seed 5843 · 3,000 entries

| Variant | Additional fixture inputs | R@1/5/10/20 | P@1/5/10/20 | MRR / nDCG@10 | Groups@10 | Complete multi@10 | Returned relevance@10 | Obsolete / wrong-person hits | Nonempty on unanswerable | Private / superseded hits |
|:---|:---|:---|:---|:---|---:|---:|---:|---:|---:|---:|
| bm25 | — | 26.8% / 63.9% / 86.9% / 88.4% | 31.2% / 15.3% / 10.4% / 5.4% | 0.487 / 0.554 | 90.6% | 0/136 | 10.4% (1417/13600) | 136 / 544 | 272/272 | 0 / 0 |
| aliases | alias dictionary | 28.3% / 77.5% / 100.0% / 100.0% | 34.2% / 18.9% / 14.0% / 7.0% | 0.532 / 0.636 | 100.0% | 136/136 | 14.0% (1904/13600) | 136 / 544 | 272/272 | 0 / 0 |
| fusion | alias dictionary, passage facts | 14.7% / 79.2% / 100.0% / 100.0% | 19.1% / 19.4% / 14.0% / 7.0% | 0.492 / 0.613 | 100.0% | 136/136 | 14.0% (1904/13600) | 136 / 544 | 272/272 | 0 / 0 |
| combined | alias dictionary, passage facts, query date fields | 31.4% / 82.4% / 100.0% / 100.0% | 41.0% / 21.7% / 14.0% / 7.0% | 0.632 / 0.709 | 100.0% | 136/136 | 14.0% (1904/13587) | 136 / 366 | 272/272 | 0 / 0 |

| Variant | Selection | Context precision | Context recall | Relevant IDs retained | Irrelevant positions | Sufficient / answerable | Nonempty context | Empty on unanswerable |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|
| bm25 | Top-ten pass-through | 8.7% | 86.9% | 1417/1417 | 14903 | 1142/1360 | 1632/1632 | 0/272 |
| aliases | Top-ten pass-through | 11.7% | 100.0% | 1904/1904 | 14416 | 1360/1360 | 1632/1632 | 0/272 |
| fusion | Top-ten pass-through | 11.7% | 100.0% | 1904/1904 | 14416 | 1360/1360 | 1632/1632 | 0/272 |
| combined | Overlap gate | 8.3% | 50.0% | 680/1904 | 7478 | 680/1360 | 816/1632 | 136/272 |

Every comparable stratum reproduced the stored quality metrics at the historical output stage, including after the gate where configured.

### Independent challenge

| Variant | Additional fixture inputs | R@1/5/10/20 | P@1/5/10/20 | MRR / nDCG@10 | Groups@10 | Complete multi@10 | Returned relevance@10 | Obsolete / wrong-person hits | Nonempty on unanswerable | Private / superseded hits |
|:---|:---|:---|:---|:---|---:|---:|---:|---:|---:|---:|
| bm25 | — | 68.5% / 88.7% / 92.3% / 92.3% | 82.1% / 22.9% / 11.8% / 5.9% | 0.880 / 0.859 | 92.3% | 4/6 | 30.0% (33/110) | 1 / 3 | 7/7 | 0 / 0 |
| aliases | alias dictionary | 68.5% / 88.7% / 92.3% / 92.3% | 82.1% / 22.9% / 11.8% / 5.9% | 0.880 / 0.859 | 92.3% | 4/6 | 30.0% (33/110) | 1 / 3 | 7/7 | 0 / 0 |
| fusion | alias dictionary, passage facts | 64.9% / 94.0% / 94.0% / 94.0% | 75.0% / 24.3% / 12.1% / 6.1% | 0.857 / 0.867 | 94.0% | 5/6 | 30.6% (34/111) | 1 / 3 | 7/7 | 0 / 0 |
| fusion_graph | alias dictionary, passage facts, passage links | 64.9% / 95.2% / 95.2% / 95.2% | 75.0% / 25.0% / 12.5% / 6.2% | 0.857 / 0.876 | 95.2% | 5/6 | 27.1% (35/129) | 1 / 4 | 7/7 | 0 / 0 |
| combined | alias dictionary, passage facts, query date fields | 64.9% / 94.0% / 94.0% / 94.0% | 75.0% / 24.3% / 12.1% / 6.1% | 0.857 / 0.867 | 94.0% | 5/6 | 34.0% (34/100) | 1 / 3 | 7/7 | 0 / 0 |

| Variant | Selection | Context precision | Context recall | Relevant IDs retained | Irrelevant positions | Sufficient / answerable | Nonempty context | Empty on unanswerable |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|
| bm25 | Top-ten pass-through | 20.9% | 92.3% | 33/33 | 125 | 25/28 | 34/35 | 0/7 |
| aliases | Top-ten pass-through | 20.9% | 92.3% | 33/33 | 125 | 25/28 | 34/35 | 0/7 |
| fusion | Top-ten pass-through | 21.4% | 94.0% | 34/34 | 125 | 26/28 | 34/35 | 0/7 |
| fusion_graph | Top-ten pass-through | 19.4% | 95.2% | 35/35 | 145 | 26/28 | 34/35 | 0/7 |
| combined | Overlap gate | 20.3% | 42.9% | 13/34 | 51 | 12/28 | 13/35 | 6/7 |

Every comparable stratum reproduced the stored quality metrics at the historical output stage, including after the gate where configured.

## Diversity and interpretation

The generated schedule supplies 5,148 distinct IDs and 5,006 exact question texts across 429 instantiated stories, one underlying story family, 12 themed context variations and 72 style, language and question-slot combinations. The challenge contributes 35 independently authored questions, with story-family labels unspecified. Exact-text counts do not measure semantic independence.

Across the full historical schedule, 859 question executions repeat an ID ranked in an earlier run. 5,104 distinct IDs were actually ranked, including the challenge. At 15,000, 50,000 and 100,000 entries the same stratified 240-question sample measures the effect of adding distractor entries. The replay added zero held-out questions.

Privacy and supersession outcomes measure the supplied visibility filter. Obsolete and wrong-person outcomes count explicitly labelled distractors and are not exhaustive. An unanswerable prompt can receive a nonempty ranking or context without a generated answer. Selected context sufficiency is gold-group coverage. Claim-level accuracy, meaningful abstention by a reader, and end-to-end retrieval using automatically extracted metadata remain unevaluated.
