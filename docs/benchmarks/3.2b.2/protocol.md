# Local interpretation experiment · 3.2B.2

## Provenance and installation

[The sanitized pins](../../../Tests/Intelligence/models.json) give immutable upstream repositories, revisions, filenames, exact byte counts, licences and SHA-256 for all three artifacts. Resolve each file at `https://huggingface.co/{repository}/resolve/{revision}/{file}`. Only these text GGUF files were approved. Each matched the official repository's revision, license and LFS size and digest, and local SHA-256. No conversion, embeddings, projector or additional speech model. [Acquisition](../../../Tests/Intelligence/assets.py) keeps partial downloads separate and refuses mismatches.

| Developer and lineage | Official artifact | Bytes |
|---|---|---:|
| Google DeepMind, [Gemma 4](https://gemma.ai/models/gemma-4/model-card/) E2B instruction-tuned QAT, decoder with per-layer embeddings | [E2B Q4_0](https://huggingface.co/google/gemma-4-E2B-it-qat-q4_0-gguf/tree/675cff42a74c774d6cb76f76d8eacb49b48c9b93) | 3,349,516,256 |
| IBM, dense decoder, [Granite 4.1 3B](https://huggingface.co/ibm-granite/granite-4.1-3b) post-trained from its base | [Granite Q4_K_M](https://huggingface.co/ibm-granite/granite-4.1-3b-GGUF/tree/ab4701481089b58a082ef63cc1cee738887293ff) | 2,099,501,664 |
| Google DeepMind, Gemma 4 E4B instruction-tuned QAT, decoder with per-layer embeddings | [E4B Q4_0](https://huggingface.co/google/gemma-4-E4B-it-qat-q4_0-gguf/tree/4b4a2c1d584be7264f87aac328a1bc739ce81b6c) | 5,154,941,280 |

The Gemma GGUFs derive from the corresponding Google QAT checkpoints. IBM supplies its own quantization. Public descriptions do not provide a complete audit trail for every training source, synthetic example or teacher. No prohibited Chinese-developed base was identified in the named lineages. Absence of a disclosed dependency cannot establish the origin of every training signal. Keep these candidates research-only. All three publish Apache 2.0. [Redistribution conditions](https://www.apache.org/licenses/LICENSE-2.0#redistribution) include the licence, relevant notices and attributions, marking changes, retaining applicable NOTICE content and respecting trademark limits. Recheck the full upstream chains and licences before any distribution. No redistribution approval is implied or weights bundled.

| Build component | Exact source or input | Bytes and digest |
|---|---|---|
| [llama.cpp v1.2.0](https://github.com/ggml-org/llama.cpp/releases/tag/v1.2.0), MIT | [Official archive](https://codeload.github.com/ggml-org/llama.cpp/tar.gz/7b923e60af99239b876f33c192b736623ab573cf) at [7b923e60af99239b876f33c192b736623ab573cf](https://github.com/ggml-org/llama.cpp/commit/7b923e60af99239b876f33c192b736623ab573cf) | 41,303,644 · local SHA-256 `f9de435f3b356d0be32198a3db551c100dcf2f6a4c85afb9c0f69a986a422fc0` |
| [CMake 4.3.0](https://pypi.org/project/cmake/4.3.0/#files), build only | cmake-4.3.0-py3-none-macosx_10_10_universal2.whl | 52,487,876 · published SHA-256 `e3d83af988c4ad687201a531440dafb6bd145a696433a4e202ac6e2b3524059d` |

The CMake archive size is from PyPI for the installed wheel. uv retained the expanded package. There is no independent retained compressed copy to re-hash. The three weights, source and wheel account for 10,697,750,720 bytes of payload, excluding headers, metadata, retries and other transport overhead. Existing [Whisper base and CLI](../../speech.md) unchanged.

On a new approved setup use the following from the worktree root. Skip acquisition for verified assets. For the runtime, check the downloaded archive against the digest above before extracting beneath `.local/intelligence/runtime`. Point the relative symlink `llama` there to `llama.cpp-7b923e60af99239b876f33c192b736623ab573cf`.

```sh
python3 -B Tests/Intelligence/assets.py fetch
r="$PWD/.local/intelligence/runtime"
UV_TOOL_BIN_DIR="$r/bin" UV_TOOL_DIR="$r/uv-tools" UV_CACHE_DIR="$r/uv-cache" \
  uv tool install --no-python-downloads --python /usr/bin/python3 cmake==4.3.0
bash Tests/Intelligence/build.sh
bash Tests/Intelligence/compare.sh
python3 -B Tests/Intelligence/runner.py pilot development 12 O2,O1,O3 e2 ibm e4
python3 -B Tests/Intelligence/runner.py examples development 8 O2x ibm e4
python3 -B Tests/Intelligence/speech.py
```

## Worker and boundaries

A signed arm64 command uses static llama.cpp with embedded Metal shaders and no server. A parent opens pipes, disables worker stderr, sets a minimal environment and launches one process per model burst. A file lock excludes simultaneous runs. The sandbox denies network and access to the home directory and /Volumes, with home exceptions for the selected GGUF, build directory and scratch. Only scratch is writable within home. macOS system and temporary paths remain available. This is a limited test sandbox. Earlier policies caused startup failure in IOSurface during Metal initialization. Granting read access to the directory containing the executable resolved it. Startup requires both network and a fictional file probe to return permission denied. No real journal path is probed. Debug core files are disabled. System crash reporting is outside the worker's control. Use only synthetic inputs. No app, journal database, microphone or permission integration exists in the worker.

The pilot followed prior local SHA verification. Subsequent batches recheck the selected weight and check pressure and thermal state before launch and each entry. A non-normal pressure signal or serious or critical thermal state stops the batch and releases the worker. No resident queue. Demand-driven replay skips completed fingerprints including failures. Each fingerprint covers model digest, worker source, request and grammar. If changing runtime or hardware, use a different stage. Per-response timeout is 70 seconds with a 1 MiB bound, load limit 50 seconds. Failed sessions retain completed rows. Interruptions require an explicit resume. The app has no worker dependency or remote fallback.

The [worker](../../../Tests/Intelligence/worker.cpp) applies the embedded Jinja chat template with thinking disabled and the model's own vocabulary. It uses four threads, 4,096 context, 512-token prompt chunks, maximum 3,000 input tokens, up to 768 generated tokens, Metal offload requested for all layers, greedy sampling and the same JSON grammar. The cache is cleared before each entry. The only dynamic content is one JSON-escaped fictional text. O1 returns full paragraphing and punctuation, O2 proposes exact sparse edits, O3 returns a free rewrite. Each also returns actions, local dates and alert intent, moods, completions and progress. No tools. The O2x follow-up demonstrates abstention and array formatting with three independent invented examples after the initial pilot showed fabricated field values and empty arrays. No extra inference pass.

## Evaluation design

The new fixed corpus has 24 development, 24 validation and 72 evaluation entries, including 72 voice-style entries and 42 Romanized Hinglish entries. All are fictional. Gold labels and alternative acceptable readings live separately from the inference request. The fixed local clock is Monday 7 December 2026 at 09:00 Asia/Kolkata. The pilot uses 12 development entries shared by all nine configurations. The examples follow-up uses the first eight of that sample. Neither validation nor evaluation labels drive prompt changes. Scripts and recognized speech are paired diagnostic inputs derived from development only. Keep the [previous held-out results](../3.2b.1/heldout.json) frozen.

[Swift comparison](../../../Tests/Intelligence/Compare.swift) compiles build 8 from its exact commit and the new native analyzer separately. Hybrid replay leaves extraction with native rules. Only exact, non-overlapping single-use replacements or full text preserving the ordered case-sensitive words, with narrowly allowed sentence punctuation, can change the reading. Newlines in the original veto changes. Selective replay tries the same gate only on voice with at least 18 words and no line breaks or terminal punctuation anywhere. Report simulated invocation count and replay cost separately. Replay costs omit loading and combine observed model round trips with native timings. No replay output reaches the store.

[Scoring](../../../Tests/Intelligence/score.py) is deterministic. One-to-one matches require literal source evidence and lexical anchors or a mood label. Also inspect the stricter title anchors. Exact due and explicit notification scores require a matched task. Failures cost recall. Precision with no predictions is undefined. Wilson intervals describe each ratio under an independence assumption that repeated labels within entries can violate. A quote does not establish intent. The scorer cannot adjudicate attribution, idiom, voice, sarcasm or a semantic change caused by punctuation. Reading metrics compare word order, added and dropped words, digits, time, negation and other protected tokens, exact alternatives and nearest-reference similarity by kind. Treat lexical risk as a review signal. Human ratings are pending. No automatic metric establishes 99% preservation.

Durations use monotonic clocks. Warm samples exclude each process's first request. Short means at most 40 whitespace-separated words, medium 41–139 and long at least 140. p95 uses nearest rank. Cold means process start with ordinary filesystem caches, no forced cache eviction. Report mapped RSS separately from kernel physical footprint. Neither is a complete attribution of shared GPU memory. OS task energy counters are estimates in nanojoules. Battery percentages, swap and pressure are whole-machine endpoint observations. No direct power meter or GPU utilization sampling. Do not equate offload support with a percentage of GPU use.

## Reproduce the expansion

Run these in order after the pilot and scripted speech steps. If pressure interrupts a model, stop and retain its results. After the E4 pressure deferral the examples report used Granite alone. E4 prompts with zero completed examples are excluded. The initial sessions for the two failed loads have no endpoint sample. The diagnostic retry recorded level 2 pressure and level 1 thermal state. The pilot predates the per-entry guard.

~~~sh
t=Tests/Intelligence
d=docs/benchmarks/3.2b.2
python3 -B "$t/report.py" pilot development e2:O2 e2:O1 e2:O3 ibm:O2 ibm:O1 ibm:O3 e4:O2 e4:O1 e4:O3
python3 -B "$t/report.py" examples development ibm:O2x
python3 -B "$t/runner.py" validate validation 24 O2x ibm
python3 -B "$t/runner.py" validate validation 24 O3 ibm
python3 -B "$t/report.py" validate validation ibm:O2x ibm:O3
python3 -B "$t/blind.py" "$d/review.md" "$d/key.json" ibm:O2x ibm:O3
for split in script speech; do
  python3 -B "$t/runner.py" "$split" "$split" 6 O2x ibm
  python3 -B "$t/report.py" "$split" "$split" ibm:O2x
done
bash "$t/preserve.sh"
python3 -B "$t/runner.py" final evaluation 72 O2x ibm
python3 -B "$t/report.py" final evaluation ibm:O2x
python3 -B "$t/lifecycle.py" ibm
python3 -B "$t/tables.py"
python3 -B "$t/medium.py"
~~~

The 120 entries contain no 41–139 word samples. The [additional latency probe](medium.json) concatenates unrelated short development texts to span that range. These 21 inputs are timing-only. They do not increase the independent quality sample. The [blinded packet](review.md) uses only validation results. Open [the key](key.json) after recording preferences. The app's no-weight check requires a signed QA build and the existing fictional scale fixture. Use bash Tests/Intelligence/no-weights.sh. The local qa.py and inventory.py utilities use this run's ignored log names and dependency metadata. The inventory includes nested rows, so do not sum all rows.
