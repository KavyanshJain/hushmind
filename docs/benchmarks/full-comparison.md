# Fictional memory retrieval comparisons

These are standalone model-free Python and SQLite measurements. Timing includes retrieval, ranking and passage IDs. Fresh connections share the operating system cache.

Date window and metadata variants receive fixture-supplied query fields. Structured retrieval uses supplied benchmark facts even when it accepts only query text.

**Validation finalists** aliases, fusion_diversity, fusion

## development-3091-300

300 entries, 156 ranked questions, 156 authored questions, 132 distinct supplied labels, 13.2 ms index build, 0.46 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 15.4% | 20.0% / 10.0% | 13/13 | 0/13 | 26/26 | 0 | 0.028 / 0.035 | 3.8 |
| exact | Query text | 0.0% | 0.0% / 0.0% | 0/13 | 0/13 | 26/26 | 0 | 0.019 / 0.021 | 2.6 |
| bm25 | Query text | 94.2% | 99.0% / 97.8% | 13/13 | 10/13 | 0/26 | 0 | 0.104 / 0.107 | 10.4 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.236 / 0.261 | 27.4 |
| combined | Query + fields | 55.4% | 60.0% / 50.0% | 13/13 | 0/13 | 0/26 | 0 | 0.797 / 0.873 | 98.6 |

Process high-water RSS 27.1 MiB. Incremental append / correction / forgetting 0.688 / 0.169 / 0.162 ms.

## validation-1741-3000

3,000 entries, 1,632 ranked questions, 1,632 authored questions, 1,377 distinct supplied labels, 67.8 ms index build, 3.71 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 136/136 | 0/136 | 272/272 | 0 | 0.051 / 0.060 | 62.6 |
| exact | Query text | 0.0% | 0.0% / 0.0% | 0/136 | 0/136 | 272/272 | 0 | 0.030 / 0.034 | 32.7 |
| fts_recency | Query text | 0.8% | 1.2% / 0.9% | 0/136 | 0/136 | 0/272 | 0 | 0.214 / 0.232 | 215.5 |
| bm25 | Query text | 77.2% | 84.1% / 74.7% | 136/136 | 0/136 | 0/272 | 0 | 1.269 / 1.434 | 1133.7 |
| field_bm25 | Query text | 77.2% | 84.1% / 74.7% | 136/136 | 0/136 | 0/272 | 0 | 1.254 / 1.397 | 1136.5 |
| normalization | Query text | 77.2% | 84.1% / 74.7% | 136/136 | 0/136 | 0/272 | 0 | 1.254 / 1.411 | 1157.0 |
| phrase | Query text | 80.6% | 86.7% / 77.8% | 136/136 | 0/136 | 0/272 | 0 | 1.414 / 1.515 | 1291.1 |
| prefix | Query text | 77.2% | 84.1% / 74.7% | 136/136 | 0/136 | 0/272 | 0 | 1.273 / 1.397 | 1147.2 |
| temporal | Query + fields | 81.9% | 89.8% / 80.5% | 136/136 | 19/136 | 0/272 | 0 | 1.155 / 1.285 | 932.7 |
| recency | Query text | 76.1% | 81.8% / 74.4% | 136/136 | 0/136 | 0/272 | 0 | 1.268 / 1.439 | 1181.5 |
| aliases | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.332 / 1.490 | 1240.3 |
| structured | Query text | 70.5% | 67.9% / 75.6% | 0/136 | 46/136 | 0/272 | 0 | 0.625 / 0.774 | 809.4 |
| structured_metadata | Query + fields | 75.5% | 71.0% / 80.0% | 0/136 | 136/136 | 0/272 | 0 | 0.542 / 0.568 | 434.7 |
| structured_boost | Query text | 77.6% | 84.1% / 75.6% | 136/136 | 0/136 | 0/272 | 0 | 1.440 / 1.599 | 1320.0 |
| fusion_raw | Query text | 89.0% | 93.6% / 91.7% | 136/136 | 0/136 | 0/272 | 0 | 1.758 / 1.911 | 1950.9 |
| fusion | Query text | 99.0% | 99.9% / 99.8% | 136/136 | 129/136 | 0/272 | 0 | 1.813 / 1.981 | 2040.9 |
| fusion_diversity | Query text | 99.7% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 2.359 / 2.521 | 2931.2 |
| fusion_graph | Query text | 98.8% | 99.9% / 99.5% | 136/136 | 123/136 | 0/272 | 0 | 1.918 / 2.129 | 2140.3 |
| fusion_metadata | Query + fields | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.594 / 1.820 | 1476.8 |
| lightweight | Query text | 60.0% | 60.0% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 1.356 / 1.538 | 1303.6 |
| combined_text | Query text | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.410 / 2.619 | 3018.7 |
| combined | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.241 / 2.479 | 2648.3 |
| combined_graph | Query + fields | 56.1% | 52.2% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.266 / 2.509 | 2714.7 |
| ablate_normalization | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.102 / 3.134 | 2323.6 |
| ablate_aliases | Query + fields | 60.0% | 60.0% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.172 / 2.420 | 2563.3 |
| ablate_fusion | Query + fields | 60.0% | 60.0% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 1.748 / 1.908 | 1935.9 |
| ablate_diversity | Query + fields | 58.1% | 56.2% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 1.973 / 3.639 | 1890.8 |
| ablate_abstention | Query + fields | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 2.385 / 3.188 | 2722.8 |
| sweep_title_weight_low | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.246 / 2.490 | 2665.4 |
| sweep_title_weight_high | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.257 / 2.465 | 2666.9 |
| sweep_pool_20 | Query + fields | 58.4% | 56.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.103 / 2.319 | 2427.8 |
| sweep_pool_40 | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.441 / 2.659 | 2928.2 |
| sweep_limit_5 | Query + fields | 53.0% | 56.0% / 50.0% | 136/136 | 0/136 | 0/272 | 0 | 2.112 / 2.283 | 2406.6 |
| sweep_limit_10 | Query + fields | 58.9% | 57.8% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.144 / 2.361 | 2499.3 |
| sweep_recency_10 | Query + fields | 58.7% | 57.4% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.292 / 2.569 | 2707.1 |
| sweep_recency_25 | Query + fields | 58.0% | 56.0% / 60.0% | 136/136 | 0/136 | 0/272 | 0 | 2.338 / 2.637 | 2740.7 |

Process high-water RSS 39.6 MiB. Incremental append / correction / forgetting 1.360 / 0.155 / 0.153 ms.

## heldout-5843-300

300 entries, 156 ranked questions, 156 authored questions, 132 distinct supplied labels, 11.9 ms index build, 0.50 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 13/13 | 0/13 | 26/26 | 0 | 0.036 / 0.038 | 4.6 |
| bm25 | Query text | 92.1% | 97.6% / 92.2% | 13/13 | 6/13 | 0/26 | 0 | 0.117 / 0.128 | 12.4 |
| aliases | Query text | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.139 / 0.154 | 15.1 |
| structured | Query text | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.083 / 0.090 | 10.8 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.248 / 0.296 | 29.7 |
| temporal | Query + fields | 97.9% | 98.1% / 100.0% | 13/13 | 12/13 | 0/26 | 0 | 0.115 / 0.130 | 12.4 |
| structured_metadata | Query + fields | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.076 / 0.080 | 7.4 |
| fusion_diversity | Query text | 99.6% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.810 / 0.877 | 110.1 |
| normalization | Query text | 92.1% | 97.6% / 92.2% | 13/13 | 6/13 | 0/26 | 0 | 0.126 / 0.135 | 14.0 |
| fusion_graph | Query text | 100.0% | 100.0% / 100.0% | 13/13 | 13/13 | 0/26 | 0 | 0.274 / 0.297 | 34.3 |
| combined | Query + fields | 50.8% | 60.0% / 40.0% | 13/13 | 0/13 | 13/26 | 0 | 0.865 / 1.013 | 111.1 |

Process high-water RSS 39.6 MiB. Incremental append / correction / forgetting 0.959 / 0.181 / 0.163 ms.

## heldout-5843-3000

3,000 entries, 1,632 ranked questions, 1,632 authored questions, 1,377 distinct supplied labels, 68.8 ms index build, 3.80 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 136/136 | 0/136 | 272/272 | 0 | 0.058 / 0.066 | 74.1 |
| bm25 | Query text | 86.9% | 89.6% / 91.7% | 136/136 | 0/136 | 0/272 | 0 | 1.236 / 1.362 | 1136.6 |
| aliases | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.278 / 1.388 | 1204.2 |
| structured | Query text | 80.0% | 80.0% / 80.0% | 0/136 | 136/136 | 0/272 | 0 | 0.571 / 0.667 | 727.9 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.850 / 2.030 | 2018.6 |
| temporal | Query + fields | 90.7% | 94.8% / 94.4% | 136/136 | 74/136 | 0/272 | 0 | 1.159 / 1.293 | 944.2 |
| structured_metadata | Query + fields | 80.0% | 80.0% / 80.0% | 0/136 | 136/136 | 0/272 | 0 | 0.490 / 0.531 | 400.4 |
| fusion_diversity | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 2.351 / 2.541 | 2863.6 |
| normalization | Query text | 86.9% | 89.6% / 91.7% | 136/136 | 0/136 | 0/272 | 0 | 1.241 / 1.354 | 1160.1 |
| fusion_graph | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.851 / 2.031 | 2052.5 |
| combined | Query + fields | 50.0% | 60.0% / 40.0% | 136/136 | 0/136 | 136/272 | 0 | 2.317 / 2.495 | 2614.3 |

Process high-water RSS 41.4 MiB. Incremental append / correction / forgetting 1.315 / 0.168 / 0.165 ms.

## heldout-5843-15000

15,000 entries, 240 ranked questions, 1,728 authored questions, 1,599 distinct supplied labels, 471.6 ms index build, 24.64 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 16/16 | 0/16 | 80/80 | 0 | 0.233 / 0.263 | 34.8 |
| bm25 | Query text | 86.9% | 89.2% / 90.4% | 16/16 | 0/16 | 0/80 | 0 | 9.227 / 10.189 | 783.2 |
| aliases | Query text | 99.8% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 9.678 / 10.590 | 827.4 |
| structured | Query text | 80.0% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 0.693 / 0.764 | 125.5 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 10.505 / 12.106 | 980.6 |
| temporal | Query + fields | 90.6% | 94.2% / 93.3% | 16/16 | 7/16 | 0/80 | 0 | 8.950 / 10.903 | 661.3 |
| structured_metadata | Query + fields | 80.0% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 0.677 / 0.733 | 85.9 |
| fusion_diversity | Query text | 100.0% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 10.813 / 12.038 | 1088.0 |

Process high-water RSS 61.8 MiB. Incremental append / correction / forgetting 1.194 / 0.217 / 0.177 ms.

## heldout-5843-50000

50,000 entries, 240 ranked questions, 1,728 authored questions, 2,018 distinct supplied labels, 1769.8 ms index build, 86.51 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 16/16 | 0/16 | 80/80 | 0 | 0.177 / 0.345 | 26.1 |
| bm25 | Query text | 87.2% | 90.4% / 90.4% | 16/16 | 0/16 | 0/80 | 0 | 31.963 / 35.635 | 2545.3 |
| aliases | Query text | 99.4% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 32.741 / 35.367 | 2666.1 |
| structured | Query text | 80.0% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 1.149 / 1.357 | 201.5 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 33.671 / 38.483 | 2886.3 |
| temporal | Query + fields | 90.9% | 94.6% / 93.8% | 16/16 | 9/16 | 0/80 | 0 | 29.067 / 32.576 | 2097.8 |
| structured_metadata | Query + fields | 80.0% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 0.941 / 1.050 | 112.4 |
| fusion_diversity | Query text | 100.0% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 35.166 / 37.187 | 3035.9 |

Process high-water RSS 107.8 MiB. Incremental append / correction / forgetting 1.145 / 0.175 / 0.154 ms.

## heldout-5843-100000

100,000 entries, 240 ranked questions, 1,728 authored questions, 2,595 distinct supplied labels, 3652.0 ms index build, 173.78 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 16/16 | 0/16 | 80/80 | 0 | 0.326 / 0.730 | 47.3 |
| bm25 | Query text | 86.9% | 90.4% / 90.4% | 16/16 | 0/16 | 0/80 | 0 | 64.712 / 69.921 | 5100.7 |
| aliases | Query text | 99.4% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 67.979 / 89.061 | 5503.2 |
| structured | Query text | 79.7% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 2.298 / 3.654 | 302.7 |
| fusion | Query text | 99.7% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 70.276 / 92.255 | 5781.7 |
| temporal | Query + fields | 90.9% | 94.6% / 94.2% | 16/16 | 10/16 | 0/80 | 0 | 58.030 / 69.799 | 4281.5 |
| structured_metadata | Query + fields | 80.0% | 80.0% / 80.0% | 0/16 | 16/16 | 0/80 | 0 | 1.342 / 1.422 | 153.8 |
| fusion_diversity | Query text | 99.7% | 100.0% / 100.0% | 16/16 | 16/16 | 0/80 | 0 | 66.868 / 72.275 | 5771.7 |

Process high-water RSS 185.5 MiB. Incremental append / correction / forgetting 1.302 / 0.207 / 0.154 ms.

## heldout-9427-3000

3,000 entries, 1,632 ranked questions, 1,632 authored questions, 1,377 distinct supplied labels, 74.0 ms index build, 3.70 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 10.0% | 10.0% / 10.0% | 136/136 | 0/136 | 272/272 | 0 | 0.058 / 0.065 | 73.4 |
| bm25 | Query text | 86.9% | 90.9% / 90.9% | 136/136 | 0/136 | 0/272 | 0 | 1.262 / 1.415 | 1153.3 |
| aliases | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.331 / 1.461 | 1254.9 |
| structured | Query text | 79.9% | 79.9% / 80.0% | 0/136 | 136/136 | 0/272 | 0 | 0.521 / 0.572 | 719.3 |
| fusion | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.810 / 1.973 | 2002.7 |
| temporal | Query + fields | 90.6% | 95.3% / 94.5% | 136/136 | 54/136 | 0/272 | 0 | 1.159 / 1.308 | 947.8 |
| structured_metadata | Query + fields | 80.0% | 80.0% / 80.0% | 0/136 | 136/136 | 0/272 | 0 | 0.485 / 0.520 | 402.5 |
| fusion_diversity | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 2.332 / 2.465 | 2844.6 |
| normalization | Query text | 86.9% | 90.9% / 90.9% | 136/136 | 0/136 | 0/272 | 0 | 1.263 / 1.347 | 1167.4 |
| fusion_graph | Query text | 100.0% | 100.0% / 100.0% | 136/136 | 136/136 | 0/272 | 0 | 1.841 / 1.972 | 2060.5 |
| combined | Query + fields | 52.5% | 65.0% / 40.0% | 136/136 | 0/136 | 136/272 | 0 | 2.323 / 2.466 | 2598.4 |

Process high-water RSS 185.5 MiB. Incremental append / correction / forgetting 1.390 / 0.148 / 0.163 ms.

## challenge

35 entries, 35 ranked questions, 35 authored questions, 5 distinct supplied labels, 4.6 ms index build, 0.12 MiB.

| Variant | Inputs | Recall@10 | en / hi coverage@10 | Exact hits@10 | Complete multi@10 | Unanswerable abstentions | Privacy leaks | Warm p95 / p99 ms | CPU ms |
|:---|:---|---:|---:|---:|---:|---:|---:|---:|---:|
| journal_reference | Query text | 0.0% | 0.0% / 0.0% | 0/2 | 0/6 | 7/7 | 0 | 0.026 / 0.027 | 0.8 |
| bm25 | Query text | 92.3% | 86.5% / 100.0% | 2/2 | 4/6 | 0/7 | 0 | 0.034 / 0.038 | 1.0 |
| aliases | Query text | 92.3% | 86.5% / 100.0% | 2/2 | 4/6 | 0/7 | 0 | 0.033 / 0.034 | 1.0 |
| structured | Query text | 17.9% | 31.2% / 0.0% | 0/2 | 1/6 | 7/7 | 0 | 0.027 / 0.029 | 0.8 |
| fusion | Query text | 94.0% | 89.6% / 100.0% | 2/2 | 5/6 | 0/7 | 0 | 0.070 / 0.071 | 2.0 |
| temporal | Query + fields | 92.3% | 86.5% / 100.0% | 2/2 | 4/6 | 0/7 | 0 | 0.034 / 0.036 | 1.0 |
| structured_metadata | Query + fields | 17.9% | 31.2% / 0.0% | 0/2 | 1/6 | 7/7 | 0 | 0.030 / 0.032 | 0.8 |
| fusion_diversity | Query text | 94.0% | 89.6% / 100.0% | 2/2 | 5/6 | 0/7 | 0 | 0.231 / 0.251 | 4.0 |
| normalization | Query text | 92.3% | 86.5% / 100.0% | 2/2 | 4/6 | 0/7 | 0 | 0.042 / 0.042 | 1.2 |
| fusion_graph | Query text | 95.2% | 91.7% / 100.0% | 2/2 | 5/6 | 0/7 | 0 | 0.095 / 0.097 | 2.7 |
| combined | Query + fields | 42.9% | 50.0% / 33.3% | 2/2 | 0/6 | 6/7 | 0 | 0.226 / 0.260 | 4.4 |

Process high-water RSS 185.5 MiB. Incremental append / correction / forgetting 0.681 / 0.189 / 0.152 ms.
