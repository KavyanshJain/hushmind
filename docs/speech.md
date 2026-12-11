# Local speech

## Setup and provenance

Run `./scripts/speech-setup.sh` from the repository before building the app. It needs Xcode and either CMake or `uv`. The script checks hashes before using the downloaded source and weights. The app build copies the executable and the model into the bundle. Initial setup can use the internet. Hushmind uses the installed files on every recording.

| Bundled component | Provenance | Size on the M5 build |
| --- | --- | ---: |
| `whisper-cli` | Upstream [whisper.cpp v1.9.6](https://github.com/ggml-org/whisper.cpp/releases/tag/v1.9.6), built for arm64 with static libraries and embedded Metal kernels. The helper links only macOS system frameworks and libraries. [MIT notice](speech-whisper-cpp-license.txt) | 8,171,976 bytes |
| `ggml-base.bin` | OpenAI multilingual Whisper base (74M parameters), [published GGML conversion and checksum](https://huggingface.co/ggerganov/whisper.cpp/blob/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-base.bin). [MIT notice for the original model](speech-openai-whisper-license.txt) | 147,951,465 bytes |

The equivalent files in the Git checkout are `.local/whisper-cli` and `.local/models/ggml-base.bin`. The bundle includes both MIT notices in `Contents/Resources/Licenses`. Settings accepts compatible local Whisper GGML `.bin` weights. A corrupt or unreadable model leaves the audio available for retry. Whisper `.pt`, `.safetensors`, and generic GGUF files require conversion or a different runtime.

Sarvam describes a 74M-parameter Edge speech recognizer that runs without a network connection on supported devices. Public Sarvam materials checked on 10 December 2026 provided neither a downloadable Edge speech package for macOS nor permission to redistribute those weights in a free public app. The published Sarvam terms grant limited access and use, and their public model catalog includes separate models such as Shuka and Sarvam-Translate. The hosted Saaras API offers code-mixed output. Edge remains a candidate if Sarvam provides a macOS package and explicit redistribution terms. [Edge technical announcement](https://www.sarvam.ai/blogs/sarvam-edge) · [Sarvam model catalog](https://huggingface.co/sarvamai/models) · [Sarvam terms](https://www.sarvam.ai/terms-of-service) · [Sarvam EULA](https://www.sarvam.ai/eula) · [Saaras API](https://docs.sarvam.ai/api/api-guides-tutorials/speech-to-text/overview)

## Capture and offline inference

- The system microphone permission request comes before file creation. `AVAudioRecorder` writes signed 16-bit mono PCM at 16 kHz directly to the caller's WAV path inside the encrypted vault. Pause and resume operate on that file. Save finalizes the WAV header and synchronizes the file before the journal commits it and queues inference.
- Each job starts a separate utility-priority process on a serial queue with its own model lifetime. The helper releases memory at each exit. Pausing processing cancels the active invocation, and retry starts again from the retained recording.
- Hushmind builds the helper with `WHISPER_CURL=OFF` and launches it using macOS `sandbox-exec` with `network*` denied. Only model and audio paths and fixed flags appear in the arguments. The helper receives the encrypted vault directory for temporary paths. It returns text over an anonymous pipe and sends diagnostics to `/dev/null`. If the sandboxed helper fails to start, the job stays available for retry.
- Whisper gets automatic language detection and the transcription task. The app applies local script transliteration to recognized Hindi written in Devanagari or Urdu script. This changes how recognized words are written. It cannot recover words that Whisper translated, omitted or misheard, or restore vowels missing from Urdu spelling.

## Speech experiment

Run `./scripts/speech-smoke.sh` from a normal Mac Terminal. The test needs `ffmpeg`, Xcode, and the built-in Samantha, Lekha and Aman voices. It makes fictional recordings with `say`, converts them to 16 kHz mono WAV, and uses Hushmind's actual `LocalSpeech` API with the Metal-enabled helper. Pass a compatible model as the optional positional argument to compare it. A measured time includes child startup, model load, and decoding. The table shows two base runs on an Apple M5 with 16 GB of unified memory and macOS 27.2.1. Clip lengths shown come from the most recent fixture generation. The two languages use synthetic voices, so pronunciation and accuracy on real recordings need separate testing.

| Fixture | Length | Base time | What came back |
| --- | ---: | ---: | --- |
| Samantha, English | 5.619 s | 0.315–0.356 s | Preserved finishing the backend, calling Maya and writing down three goals. Punctuation changed. |
| Lekha, Hindi and English | 6.504 s | 0.385–0.387 s | Translated the Hindi opening to “Today's day was big” and changed the timing of meeting Maya. Kept the English backend and journal phrases. Hinglish quality check failed. |
| Aman, Latin-script Hindi and English | 6.879 s | 0.425–0.434 s | Preserved the English backend and search phrases. The recognizer chose Urdu spelling, and Latin transliteration returned “aj ka dyn brya tha” and damaged names and vowels in the second sentence. Hinglish quality check failed. |

The optional [multilingual small-q5_1 model](https://huggingface.co/ggerganov/whisper.cpp/blob/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-small-q5_1.bin) is 190,085,487 bytes and also uses the MIT license. The publisher's digest is `ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb`. Its measured run took 1.397 seconds on the English clip, 1.411 seconds on the Lekha clip, and 0.710 seconds on the Aman clip. It produced “Mahya” in English, respelled the English sounds phonetically on the Lekha clip, and substantially improved the Hindi and names on the Aman clip. The Aman output still included errors such as “aj ka din badiya ta,” “mitim,” and an extra “a'i.” These trade-offs kept base as the bundled English-first model. To reproduce, save the verified file locally and run `./scripts/speech-smoke.sh /path/to/ggml-small-q5_1.bin`.

After generating the fixtures, run `./scripts/speech-decoding-check.sh .local/models/ggml-base.bin /path/to/ggml-small-q5_1.bin` to compare raw recognition. This runs the same two mixed clips with automatic language detection and a Hindi hint, each with and without an unrelated Roman Hindi and English prompt. The Hindi hint alone left all four outputs identical to automatic detection. The prompt did not preserve the Hindi opening on either base-model clip. It also turned the English backend and search phrases into phonetic Devanagari on the small model's Aman clip. The best overall output on the Aman clip came from small without a prompt. None of these variations made both clips naturally readable while retaining the English words, so Hushmind keeps automatic language detection and offers the existing local model picker.

The smoke check reports each failure and proceeds through the other checks. An unprofiled client connected to a TCP loopback listener. A client launched with the exact inference profile received a permission denial. Real English and mixed fixture inference completed under that profile. During a two-minute fixture transcription, `lsof -nP -a -p <helper-pid> -i` found zero internet sockets in 31 samples, with roughly 100 ms between samples. The OS access-denied branch was simulated using the capture authorization seam and left no file. Cancelling an active helper decoding the same two-minute fixture took 7–72 ms in the base runs. The [30-minute transcription and journal load](load.md) used a separate fixture.

## Apple Foundation Models for a later release

`SystemLanguageModel.default` was available on the reference M5 and reported support for `en-IN` and `en-US`. The structured probe classified a fictional completion, “Finished the backend on 6 December,” separately from an unconfirmed plan, “Call Maya on 3 December.” This verifies a small on-device structured extraction. A reflection evaluation would need more dated passages and coverage of conflicting and missing evidence. Availability depends on Apple Intelligence and its installed system model. Hushmind's first speech milestone uses Whisper. A later integration can select `SystemLanguageModel` explicitly because the same framework also exposes cloud providers. [System model API](https://developer.apple.com/documentation/FoundationModels/SystemLanguageModel) · [Generation and availability](https://developer.apple.com/documentation/FoundationModels/generating-content-and-performing-tasks-with-foundation-models) · [Framework providers](https://developer.apple.com/documentation/FoundationModels/)

Compile and run the same synthetic probe on macOS 26 or later from a normal Mac Terminal after setting up the local tools.

```sh
xcrun swiftc -swift-version 6 -parse-as-library Tests/Speech/FoundationModelsProbe.swift \
  -o .local/foundation-models-probe
.local/foundation-models-probe
```

## Candidates for the mixed-language evaluation

Oriserve Apex targets Roman-script Hindi-English transcription. A local English regression check and naturally spoken fictional Hindi-English recordings are needed before choosing it as a default. The current project selects OpenAI Whisper and accepts compatible local whisper.cpp models. [Oriserve Apex model card](https://huggingface.co/Oriserve/Whisper-Hindi2Hinglish-Apex)

Sarvam lists Apple silicon support and commercial-partnership access for the Edge runtime. The product page describes both fully offline operation and an optional cloud overflow path. Hushmind would need an offline-only integration and explicit redistribution rights for its free Mac release. Those rights and hardware results have yet to be verified for this project. [Sarvam Edge](https://www.sarvam.ai/products/edge)
