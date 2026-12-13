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

## Native app during active transcription

Run these serially from the experimental checkout with the original speech assets and QA prerequisites. Each invocation creates a disposable encrypted vault in the signed `app.hushmind.lab.qa` build. The first 50k entries come from the v4 journal fixture. The 100k cases append 50k older fictional rows. The sparse reference uses the original 2,000 ledger memories, with explicit fixture consent. The six density cases use the same mix as above. The no-memory control runs without the additional writer. Skipping the two post-run idle windows leaves the active trial unchanged.

```sh
export HUSHMIND_QA_ACTIVE_ONLY=1
scripts/verify-app.sh memoryLoad
scripts/verify-app.sh memoryLoad
for entries in 50000 100000; do
    for records in 4000 25000 "$entries"; do
        HUSHMIND_QA_ENTRIES="$entries" HUSHMIND_QA_MEMORIES="$records" scripts/verify-app.sh densityLoad
    done
done
scripts/verify-app.sh load
```

[SwiftUILoad](../../Tests/App/SwiftUILoad.swift) saves a 30-minute loop of public sample audio, runs the actual local recognizer, types into Quick Capture, scrolls the timeline and cycles ordinary searches. In the memory arms a utility task writes and searches for a broad ledger prefix on that same connection, rebuilds every 20 cycles and sleeps 100 ms between cycles. Each row is a separate run. The cycles are paced after completion, so throughput can fall under contention. Search includes debounce through matching published rows. Insertion and scroll time cover local AppKit calls. The save measures one Command-Return to observed panel closure with a separate commit and search assertion. Every row observed a committed save and completed speech. The stronger filtered-search evidence is detailed below.

| Entries | Memories | Speech observed s | Cycles | Rebuilds | Searches | Journal search p95 ms | Insert p95 ms | Scroll p95 ms | Save once ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50k | 2k | 16.987 | 134 | 6 | 25 | 105.673 | 0.904 | 0.477 | 103.797 |
| 50k | 2k | 16.745 | 133 | 6 | 25 | 105.275 | 0.994 | 0.437 | 107.495 |
| 50k | 4k | 16.866 | 141 | 7 | 25 | 95.79 | 0.873 | 0.437 | 103.31 |
| 50k | 25k | 16.731 | 116 | 5 | 25 | 103.82 | 0.688 | 0.447 | 110.723 |
| 50k | 50k | 16.894 | 97 | 4 | 25 | 132.431 | 0.701 | 0.475 | 109.367 |
| 100k | 4k | 16.874 | 142 | 7 | 25 | 104.53 | 0.939 | 0.461 | 117.908 |
| 100k | 25k | 16.757 | 116 | 5 | 25 | 116.193 | 1.061 | 0.477 | 99.041 |
| 100k | 100k | 17.026 | 74 | 3 | 25 | 176.688 | 0.867 | 0.423 | 234.003 |
| 50k | 0 | 16.824 | 0 | 0 | 25 | 99.083 | 0.988 | 0.467 | 105.299 |

These are within-run nearest-rank statistics. With 25 searches the estimated p95 is the second slowest observation. No population tail bound or significance is implied. The original 50k target held, including both sparse repeats. All six extensions were also below 200 ms. The largest case completed 74 cycles versus 142 at 100k / 4k, and its individual save took 234 ms. Standalone reset, broad searches and shared-connection stalls deserve separate profiling before any background scheduling. The full older retrieval experiment was not repeated at these densities.

## Verification after independent review

The first nine active trials checked the marker and transcript against a potentially stale page after saving. Their timed query samples came from a separate observer of published matches and remain valid. The new post-run check requires two distinct single-result queries and repeats both after sealing and reopening. Six original vaults passed the new check in a rebuilt host (both 2k, all three 50k density cases and 100k / 4k). These cross-build reopens took 5.8–10.3 s including unlocking. A seventh could not unlock its QA keychain item. No further old fixture was opened. These separate unlock checks do not represent same-build launch performance.

Rechecked the other three configurations on equivalent fresh fixtures plus one 2k control of the stronger assertion. The 100k / 25k setup also had two starts with no measurements following a failed reminder UI test. One process idled before seeding memories. A subsequent startup deadline caught a journal scene that never appeared. Passing `-ApplePersistenceIgnoreState YES` to the QA host isolates runs from prior window state. See the [verification log](../development/3.2a-progress.md).

| Entries | Memories | Speech observed s | Cycles | Rebuilds | Searches | Journal search p95 ms | Insert p95 ms | Scroll p95 ms | Save once ms |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 50k | 2k | 16.808 | 132 | 6 | 25 | 94.23 | 0.692 | 0.449 | 91.601 |
| 100k | 25k | 16.755 | 118 | 5 | 25 | 111.847 | 0.809 | 0.436 | 188.589 |
| 100k | 100k | 16.719 | 77 | 3 | 25 | 181.264 | 0.883 | 0.381 | 335.76 |
| 50k | 0 | 16.909 | 0 | 0 | 25 | 100.906 | 0.965 | 0.441 | 98.051 |

All four fresh checks passed both on the active host and after reopening. The 100k / 100k repeat measured 181.264 ms p95, with a 335.760 ms single save. The two observations indicate potential contention at high density. More samples and direct profiling are needed to attribute it.
