# First runnable milestone

Tested on 10 December 2026 on an Apple M5 MacBook Air with 16 GB unified memory, macOS 27.2.1 and the macOS 27.2 SDK. Hushmind targets macOS 26 and later on Apple silicon. The optimized QA build uses the shipping SwiftUI views, session, encryption, SQLite and speech code with a separate bundle identifier and data directory. Test instrumentation is compiled out of the personal app.

On 11 December, the personal Release bundle passed deep code-signature verification and opened its own mounted journal. With the window visible and no active job, five consecutive one-second samples after the initial sample showed **0.0–0.1% CPU** in the actual Hushmind process.

## Acceptance

| Check | Observation |
| --- | --- |
| Capture on the built-in microphone | The instrumented app had macOS audio permission, recorded for one second, paused, resumed, recorded for another second, saved audio-only and deleted that test entry. |
| Denied microphone | Injecting denial into the production authorization check produced the actionable error and left no recording on disk. The OS-level permission setting was left intact. |
| Durable save and quit | The test saved a typed entry and a voice recording while processing was paused. Both survived process exit, vault detach and reopen. Tests also cover abrupt process exit and reclaiming an interrupted job lease. |
| Failure and retry | An incompatible local model caused transcription to fail while the only recording stayed available. Retrying with the bundled model completed the same entry. |
| Offline transcription, editing and retention | A real WAV was decoded with networking denied. The test found the transcript, edited it, searched the edit and verified the original remained readable after immediate audio expiry. |
| Appearance | Warm light and graphite, native glass, an inactive panel, keyboard controls, and reduced-effects versions were exercised. Graphite and the Moss accent survived relaunch. See [visual checks](design.md). |
| Language | The English fixture retained its meaning. Both mixed-language fixtures missed the natural Romanized Hinglish target. See [speech experiments](speech.md) for English words, Hindi words and names affected. |
| Open recordings and idle | The model runs in a short-lived worker. The journal reads its index and passages without opening saved audio. The visible-journal visual fixture reached 0.0% CPU in five one-second samples. The encrypted SwiftUI workload averaged 1.70% of one core immediately after completion. |

## Launch on the reference Mac

The final five cold-process launches of the same sealed, 50,000-entry QA journal took **1.318–1.380 seconds** (median **1.324 seconds**). These runs missed the one-second target. Each launch remounted the encrypted vault with the OS filesystem cache available. Timing ended after recent entries were loaded, the window received a display pass, and the floating recorder opened. First-time vault creation plus installation of the fixture took 2.672 seconds. A separate app launch reattached the previously mounted fixture after abrupt exit in 0.289 seconds. A machine-reboot cold-cache test was outside this run.

The app registered Control–Option–Space in each launch test. Synthetic global keyboard injection requires host accessibility permission and was skipped on this host. The keyboard record, pause and save checks posted events directly into Hushmind’s native window.

## Scale and load

The 50,000-entry SQLite test measured **65.59 ms p95** across 960 warm searches. The workload contains 580–591 bytes per text version per entry. The separate SwiftUI test measured **150.05 ms p95** from a search-binding change through publication of matching results during transcription. The single 30-minute input was an 11-second public speech sample repeated to length. The QA app showed its searchable transcript **17.83 seconds** after save returned. Short synthetic text and repeated speech limit extrapolation to real personal journals.

For query mix, memory, energy, typed-save timing and early idle CPU, see the [storage measurements](storage.md) and [interactive load results](load.md). The latter includes the first performance miss and the repeat run.

## Reproduce

```sh
Tests/Storage/run.sh
Tests/Storage/run.sh benchmark
scripts/verify-app.sh
scripts/verify-app.sh microphone
scripts/verify-app.sh load
scripts/speech-smoke.sh
```

The microphone phase uses actual audio input for about two seconds and deletes the test entry. Other app verification phases use public or fictional material. The speech experiment reports English and mixed-language quality separately from the network, denial and cancellation checks. macOS can require permission for the microphone and for tools that inspect their own running windows.

## Limits

VoiceOver navigation, real-person Hinglish accuracy, a reboot-cold filesystem cache, and behavior on an older macOS 26 machine remain unverified. The app uses a local ad-hoc signature. Public release signing, reminders, optional organization, user-reviewed feelings, memory and reflections are subsequent work.
