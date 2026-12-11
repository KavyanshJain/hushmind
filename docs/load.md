# Transcription under interactive load

Measured on a MacBook Air with Apple M5, 16 GB unified memory, and macOS 27.2.1. Both checks use 50,000 fictional written entries and 30 minutes of 16 kHz mono WAV audio made by repeating the 11-second `jfk.wav` sample included with whisper.cpp 1.9.6. The production speech path uses the multilingual Whisper base model and runs its helper with networking denied.

## Optimized AppKit fixture

Run from the repository root after preparing the local speech assets. This uses a new directory under `.build/performance` with a fictional SQLite journal and a separate AppKit window.

```sh
Tests/Performance/run.sh run 1800
```

The fixture uses the production `LocalSpeech` and `JournalStore`. It inserts text into an `NSTextView`, scrolls an `NSTableView`, sends native search field actions, and durably saves notes during transcription. It also verifies the transcript was saved and can be found with FTS5.

| Measurement | Result |
| --- | ---: |
| Voice save after staging the WAV | 35.127 ms |
| Transcription wall time | 16.790 s |
| Transcription speed | 107.205× real time |
| Indexed transcript | 17,175 bytes |
| Main-queue dispatch latency | 0.040 ms p95, 1.383 ms max, n=168 |
| Native text insertion | 0.346 ms p95, 10.595 ms max, n=168 |
| Native scroll action | 0.284 ms p95, 0.324 ms max, n=68 |
| Durable typed save including queue and UI acknowledgement | 21.787 ms p95, n=16 |
| SQLite search during transcription | 82.934 ms p95, 96.008 ms max, n=33 |
| Search event through AppKit timeline refresh | 83.415 ms p95, 96.500 ms max, n=33 |
| Peak simultaneous RSS, app plus helper | 814.375 MiB |
| Peak simultaneous physical footprint, app plus helper | 717.877 MiB |
| Estimated process energy | 4.122 J app, 45.462 J helper |
| Sampled process CPU time | 1.169 s app, 12.856 s helper |
| Idle app CPU after completion | 0.026% of one core over 15.680 s |

The eight-query mix covers broad and selective terms, a prefix, accent folding, Hinglish, an exact fixture marker, and a miss. A 250 ms sampler collected 68 process samples, 66 while the helper was present. It observed zero IPv4 or IPv6 sockets with zero file-descriptor inspection failures. `nettop` returned no per-process TCP/UDP byte rows during its separate early sampling window.

The AppKit fixture stores its synthetic data in a regular local directory. The voice save measurement starts after the fixture copy. UI timings measure native control work and journal refresh without timing display frames. Energy comes from the macOS per-process estimate. It excludes whole-machine power and can miss activity between the final helper sample and exit. This single run uses repeated English speech and represents one workload on one Mac. Transcription speed and recognition can vary with the recording, model, temperature, and system load.

## Production SwiftUI QA phase

Run `scripts/verify-app.sh load` for the instrumented Release build. The phase writes its measurements to `load.json` inside the disposable acceptance directory.

The separate `load` phase opens the 50,000-entry fixture in an isolated encrypted QA vault. It passes the WAV to the normal durable-save path with the microphone input replaced by the fixture. It drives the actual Quick Capture editor and timeline scroll view, updates the production search binding, and checks that the spoken transcript and typed entry are searchable.

| Measurement | Result |
| --- | ---: |
| Voice save including the 57.6 MB fixture copy into the vault | 146.286 ms |
| Time from save return to observed transcript completion | 17.831 s |
| Job states observed during UI updates | Processing, done |
| Indexed transcript | 17,175 bytes |
| Native Quick Capture text insertion | 1.264 ms p95, n=28 |
| Typed save shortcut through observed panel close | 149.163 ms, n=1 |
| Native timeline scroll | 0.464 ms p95, n=60 |
| Search binding through populated results | 150.045 ms p95, n=28 |
| Main-actor wake delay | 29.535 ms p95, 52.601 ms max |
| App CPU over the first 15.791 s after load | 1.698% of one core |

The typed entry and the transcript were both found through production search. Search includes the 40 ms input delay. An earlier run measured 212.638 ms p95 and missed the 200 ms target. Hushmind now preserves the timeline view when a query changes, bounds its text previews and uses a shorter input delay. The repeat measured 150.045 ms p95. The early post-load CPU sample remained above the near-zero idle goal. It started after the query was cleared and the panel was hidden, so the interval includes any remaining redraw and journal refresh. The repeated test audio bypasses microphone capture. UI actions are automated in-process and timing excludes display scan-out. Memory, energy, and network measurements above come from the separate AppKit fixture.
