# Hushmind Lab 3.3B • Contextual progress recognition

**0.3.3 (13)** on codex/memory-lab-3-2a, starting at 6303ffb. The final application source is at 93a46bd. Experimental use only. Keep encouragement off. The independent evaluation missed both natural-language recall goals and could not establish relationship precision.

## What changed

Build 12 needed a capitalized multiword title or an explicit Project prefix. A question or unrelated uncertainty could silence an entire entry. Build 13 splits local reports and retains nearby reversals. Shared safeguards screen misleading completion objects, ordinary motion past a place, future expressions and retractions. A job interview cannot stand in for getting the job. Clear denials with a matching action and object can withhold a unique earlier tentative outcome. A correction to the original invalidates its old relationships immediately.

The writer can save and leave. The existing analysis worker uses original saved text, with live capture, revision, permission and suppression checks at input and commit. There is no historical scan, network inference, new download, background generator, review requirement, notification or change to the sidebar. No model is kept resident. A completed task is still evidence that its checkbox was marked.

[Architecture](memory-architecture.md) and [storage](storage.md) specify schema 10. Preserve full normalized project titles, including punctuation and token boundaries. A direct project declaration, explicit Project reference or unique declared alias can establish membership. A bare mention cannot fall back to the most recent project. Alias owners must remain permitted and competing owners cause abstention. Indexed lookups replace a history scan. Pauses, cancellations, returns, components, whole projects and life events have separate internal interpretations. Do not promote the completion of a feature to completion of its parent. Ambiguous titles, missing punctuation, speech errors and identical names remain difficult. Legacy Build 12 titles retain their old links separately from new contextual names.

## Evaluation protocol

[Build 12 evidence](milestone-3.3a.md) is unchanged. The new [English histories](../Tests/Context/independent.json) and [Hinglish probes](../Tests/Context/hinglish.json) were independently authored and frozen at 24a25d6 before the first run. SHA-256 values are 5b8d6e4ee97cc5ff8c38011c3e6cd78ce83780340fbe48d0fbe1f4a2c21b4bb5 and 579f75a87576ce8a991cf337a0425cd6070ad73f6ce1675bcd176f90f2c67045. The [scorer](../Tests/Context/Benchmark.swift) and first candidate were frozen at f71818e. The initial scores are archived at 28e0d54. One follow-up added diary fragments and time and title handling. Both datasets were exposed by then. No additional tuning followed the second run.

The independent corpus has four separate fictional histories of 12 entries. The scorer evaluates 46 language rows with 48 expected events. Exclusion and forgetting are separate operations after scoring so that broad suppression cannot erase other observations before measurement. Only text and simulated capture metadata enter natural analysis. Simulated transcripts do not measure speech recognition. A match needs the expected event kind and a literal, case-insensitive anchor in the same entry. Each prediction and label receive at most one match. Projects are scored separately. The label set treats each same-project pair as an unordered relationship, including distant events. These are correlated samples. The scorer is a proxy for meaning and does not prove semantic correctness.

## Results

Each triple means correct / predicted / expected. Precision divides by predicted and recall divides by expected. A zero prediction count leaves precision undefined.

| Candidate and set | Events | Event precision / recall | Completed | Links | Link precision / recall |
|---|---|---|---|---|---|
| [12 first independent](benchmarks/3.3a/initial.json) | 4/5/27 | 80.0% / 14.8% | 1/1/10 | 0/0/32 | — / 0% |
| [12 exposed](benchmarks/3.3a/exposed.json) | 17/18/27 | 94.4% / 63.0% | 4/4/10 | 3/3/32 | 100% / 9.4% |
| [13 first candidate, old exposed](benchmarks/3.3b/initial/exposed.json) | 20/22/27 | 90.9% / 74.1% | 5/5/10 | 16/16/32 | 100% / 50.0% |
| [13 final, old exposed](benchmarks/3.3b/follow-up/exposed.json) | 20/23/27 | 87.0% / 74.1% | 5/5/10 | 16/16/32 | 100% / 50.0% |
| [13 unseen histories](benchmarks/3.3b/initial/independent.json) | 8/8/48 | 100% / 16.7% | 4/4/20 | 0/0/172 | — / 0% |
| [13 exposed follow-up on those histories](benchmarks/3.3b/follow-up/independent.json) | 21/23/48 | 91.3% / 43.8% | 8/8/20 | 3/5/172 | 60.0% / 1.7% |

The supplied-label [storage control](benchmarks/3.3b/follow-up/structured.json) retained 27/27 events and 32/32 pairs. It supplies the excerpts, categories, occurrence identities and explicit project labels. It bypasses recognition. All five [Hinglish probes](benchmarks/3.3b/follow-up/hinglish.json) yielded no events against four expected, including one completion. No Hinglish capability is claimed.

| Natural run | Correct project / assigned / expected named | Correct project or none among matched events | Links given both endpoints correctly extracted, correct / proposed / possible |
|---|---|---|---|
| First candidate on old set | 9/9/15 | 16/20 | 16/16/21 |
| Final on old set | 9/9/15 | 16/20 | 16/16/21 |
| Unseen | 1/1/45 | 1/8 | 0/0/3 |
| Exposed follow-up | 7/8/45 | 8/21 | 3/3/29 |

Only 29 of 172 expected pairs had both events extracted correctly in the new follow-up. Even among those, recall was 10.3%. Both unsupported predictions touched history 3 day 8. Filling in some slope information for Trail Log was classified as activity instead of partial progress. That lost credit for links to days 1 and 10. No different-project merge was observed among matched endpoints. Count both unsupported links against overall precision. Zero predicted links on the blind run provides no evidence for safe merging.

The first run missed many entries without an explicit first-person verb or recognizable introduction. The exposed change improved coverage but added an extra unmatched event on the older set. Some titles describe creative work and everyday projects without a development vocabulary. Restricting implicit speakers and refusing loose associations loses these links. A new independent test would be needed to claim generalization. The 70% event and 60% link recall goals were missed on the independent histories. The 95% precision goal for links remains unproven and was missed in the follow-up.

## Trust, correction and suppression

[Focused checks](benchmarks/3.3b/checks.txt) passed all 15 project pairs across Hushmind, Maple, Maple Studio, Project Maple and lowercase project maple. Four unrelated tails retained a thesis submission. Fifteen negative cases produced zero unsupported completions in the ordinary analyzer and progress extractor. Alias collision, component boundaries, similarly named projects, recipients, places, generic activities and unnamed work passed targeted checks. No unmatched completion appeared in either natural English evaluation. No extra completion appeared for the single explicit repeat in either English set. Abstention can also pass this check.

On the independent set the one retracted claim was absent, but its presence before retraction was not established. The exclusion check ended with no accessible record (1/1). The forget fixture yielded no observation to forget (0 exercised, 1 abstention). Do not count that as successful forgetting. Separate native store checks started with real observations, applied repeated independent denials, tested removal of one denial, confirmed user authority, blocked and edited an alias, and exercised forget, exact replay, reset, stale commits and reopen. A failed write rolled back the queue token and derived records together.

Removing a source invalidates its own dependencies. A broad manual correction, rejection, deletion or forget decision still clears unconfirmed progress. A controlled forget removed all nine other tentative reports, retaining 0/9. A source may paraphrase the same event without an explicit link. Distinct names and timestamps alone cannot establish independence. Keep the existing conservative fallback, scoped whole-entry exceptions, vetoes, digests and epochs. Previously confirmed unrelated information remains under manual control. Fresh paraphrases, similar names and coincidental exact repetitions remain risks. No serious privacy failure was observed in these checks.

The migration suite passed denial of the last version write, writer interruption, rollback and retry on populated schemas 4–9. The Build 12 seed includes existing progress, a manual record, a block and pending work. These are database fixtures. Cross-build Keychain migration was not exercised. Earlier binaries cannot open the upgraded Lab vault.

## Internal period policy

A fictional week yielded four reported advances (start, learning, component completion and submission), one postponement and zero confirmed achievements. Later resumption and whole-project completion stayed outside the week. Pausing returned empty results. The API accepts up to 32 elapsed days at day boundaries and returns at most 100 permitted reports. Missing days are silent. Report-day fallback leaves actual event timing unknown. Subjectless fragments are flagged as inferred and excluded from the internal selection until confirmed.

The selection has no delivery authority. Confirmed wording alone cannot endorse a derived interpretation or project link. Before any future use, require current permission, live eligible evidence, an unambiguous outcome and time, no dispute, and a fresh suppression and dependency check. Withhold tentative, inferred, stale, repeated and ambiguous claims. An open report describes a plan, pause or attempt when written. It cannot prove the work remains unresolved. There is no new approval workflow. Automatic encouragement remains disabled.

## Performance and actual app verification

[Store measurements](benchmarks/3.3b/performance.txt) used Apple M5 and 16 GB unified memory. For 500 short saves in each process, off/on p95 was 0.550/0.834 ms for capture and 0.650/1.486 ms for analysis. Related reads of 32 peers took 0.998 ms p95 across 100 queries. The Build 12 reference was 0.526 ms. SQLite after checkpoint grew by 655,360 bytes (1.28 KiB per stored event) and sampled process footprint by 1,196,032 bytes (1.14 MiB). Samples were taken every ten entries. Directory sizes and sampled peaks are approximate measures.

For 32 repeated fictional entries of 13,560 bytes, p95 save and analysis with memory enabled were 1.64 and 36.44 ms. At 20,340 bytes they were 1.53 and 42.37 ms. The latter exceeds the 16 KiB progress cap, so only ordinary analysis runs. These tests exclude continuous recording and concurrent UI contention. The 50,000-entry storage run on schema 10 gave warm search p95 1.58 ms, fresh connection 1.85 ms and page two 0.06 ms. It preceded the final fragment rules, which did not change search.

[Native QA](benchmarks/3.3b/native.json) used the optimized app.hushmind.lab.qa identity with fictional encrypted vaults. The actual app saved mixed-case project notes, ran local speech on synthetic WAVs, verified tentative period selection and project links through two reopens, then checked exclusion and reset while preserving a transcript, a reminder and a Moodlet. Manual Memory controls, keyboard shortcuts, pause, correction and reset passed controls-only checks in both appearances. The 50,000-entry launch run reached rows and recorder in 584–643 ms on five regular reopens, median 598 ms. Setup and migration took 1,956.5 ms, exceeding one second. Moodlets opened in 91.31 ms with 36.27 ms p95 over 48 months. Regular launch and ordinary search met their goals.

The earlier 50 everyday and 86 reliability checks, analysis and notification-double suites passed. No physical microphone, live OS delivery, screenshot pixel comparison or VoiceOver test. No new interface was added. The signed arm64 Lab 0.3.3 (13) product passed strict deep verification with ad-hoc CDHash 1d8a4ceaecc991dbbb858d8759f68f66da629a99. Xcode reported simulator component mismatches but produced the macOS application. The bundled speech model matched its existing local asset.

## Reproduction

Run Tests/Context/run.sh context in the Lab checkout. Invoke .build/b13/progress with no arguments for the month, then with exposed, independent, hinglish or structured for each separate report. Use measure disabled, measure enabled and long for sequential store measurements. The original unseen binary corresponds to f71818e. Preserve initial outputs separately. Use Tests/MemoryIntegrity/run.sh and Tests/Storage/run.sh benchmark. For native checks run scripts/verify-app.sh with automatic, launch, moodLoad and memory (the last with HUSHMIND_QA_CONTROLS_ONLY=1). Use scripts/build.sh for Lab only. See the [checkpoint log](development/3.3b-progress.md) for retention and recovery.
