# Memory density on SQLite · 3.2A.1

Six sequential disposable stores on the M5 MacBook Air with 16 GiB, arm64 macOS 27.2.1, SQLite 3.54.0. The [measurements](density-3.2a.1.json) include sample counts, medians, nearest-rank p95 and p99 or individual observations. Timings are in ms unless otherwise stated. These are local samples with synthetic text. Query breadth and storage contention matter alongside row count.

## Standalone Swift store

Run `Tests/MemoryPerformance/density.sh`. Each optimized [process](../../Tests/MemoryPerformance/Density.swift) opens a fresh temporary journal. The [shared fixture](../../Tests/App/DensityFixture.swift) explicitly enables history, reserves 2% of entries for exclusions and 2% for vetoes outside the linked pool and inserts deterministic records. The mix is 25% unlinked, 65% single-source and 10% two-source, with 10% corrected and 20% with validity intervals. Every twentieth memory uses one of ten high-fan-out entries. This workload tests storage cardinality, without modelling how often a person would write or approve a memory.

Each column below reports p95 across 100 interleaved operations. Browse returns 24 at rotating offsets. Search returns 24 and context returns ten for project prefixes of varying breadth. Context checks time, consent and confirmed status. Evidence looks up a unique memory and checks its returned source count, including unlinked controls. Picker searches a numbered journal entry. Write links a new record and maintains its index. Correct and Forget act on that same record, with no pending work. The [separate comparison](../consent-3.2a.1.md) measures pending-work decisions. The initial matrix predates review fixes for preserved exceptions and event replay. No measured mutation supplied an event or reviewed exceptions.

| Entries | Memories | Browse | Search | Evidence | Context | Picker | Write | Correct | Forget |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50k | 4k | 0.72 | 1.75 | 0.14 | 1.03 | 0.07 | 0.89 | 0.99 | 1.20 |
| 50k | 25k | 0.73 | 8.19 | 0.15 | 6.56 | 0.10 | 1.26 | 1.22 | 0.95 |
| 50k | 50k | 0.78 | 15.99 | 0.17 | 12.53 | 0.11 | 0.95 | 1.00 | 0.92 |
| 100k | 4k | 0.68 | 1.76 | 0.12 | 1.00 | 0.07 | 0.94 | 0.93 | 1.01 |
| 100k | 25k | 0.72 | 8.82 | 0.16 | 6.92 | 0.12 | 1.09 | 1.06 | 0.94 |
| 100k | 100k | 0.78 | 33.44 | 0.19 | 26.89 | 0.13 | 1.33 | 1.13 | 0.96 |

Three full FTS rebuilds precede ten successive exclusions. The final reset is **one observation per store** after removing 5% of its records through those exclusions. The runner asserts that the journal count survives and checks foreign keys.

| Entries | Memories | Rebuild, all three | Links per excluded source | Exclude, min–max | Reset once |
|---:|---:|---|---:|---:|---:|
| 50k | 4k | 2.40 / 2.25 / 2.38 | 20 | 1.83–3.68 | 46.31 |
| 50k | 25k | 11.50 / 13.32 / 11.90 | 125 | 17.62–24.82 | 347.11 |
| 50k | 50k | 27.68 / 22.49 / 21.50 | 250 | 39.99–68.02 | 982.53 |
| 100k | 4k | 2.23 / 2.08 / 2.10 | 20 | 1.44–3.50 | 46.43 |
| 100k | 25k | 11.68 / 13.99 / 11.41 | 125 | 17.48–24.36 | 347.96 |
| 100k | 100k | 61.37 / 53.68 / 60.83 | 500 | 76.76–123.45 | 3789.28 |

Occupied SQLite pages exclude the freelist and sidecars. Added pages compare with the seeded, restricted journal immediately before inserting memories. FTS shadow pages are a subset. Peak resident memory is process-wide via getrusage. CPU and the macOS process energy estimate cover preparation through final checks. Estimates do not measure at the wall or include an external speech worker.

| Entries | Memories | DB MiB | Added MiB | FTS MiB | Peak RSS MiB | CPU s | Wall s | Estimated J |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50k | 4k | 32.89 | 2.46 | 0.14 | 57.91 | 0.69 | 0.87 | 3.72 |
| 50k | 25k | 46.05 | 15.62 | 0.76 | 57.94 | 1.55 | 1.78 | 9.08 |
| 50k | 50k | 61.83 | 31.40 | 1.52 | 67.67 | 3.09 | 3.35 | 18.13 |
| 100k | 4k | 63.29 | 2.47 | 0.14 | 105.55 | 0.97 | 1.15 | 5.61 |
| 100k | 25k | 76.44 | 15.62 | 0.76 | 105.55 | 1.87 | 2.09 | 10.98 |
| 100k | 100k | 123.86 | 63.04 | 3.07 | 120.13 | 8.00 | 8.36 | 45.63 |

At 4,000 memories, doubling journal size barely shifted search p95. Increasing the memory count from 4,000 to 100,000 on the larger journal raised search p95 from 1.76 to 33.44 ms. The one 3.79 s reset is a concern for shared-connection latency even when dispatched off the main actor. Keep reset atomic and measure foreground delays before deciding whether to change its design.
