# STORAGE AND CLEANUP DECISIONS

**No retained assets have been removed.** This is a proposal for later approval. All paths are relative to the Lab worktree. The ignored .local/intelligence/manifests/cleanup.md gives every absolute path, including the individual QA suites. The same directory has models.json and storage.json for checksums and measured sizes. No private inventory belongs in Git.

On the reference Mac the free-space readings were about 181 GiB before acquisition and 167 GiB after QA. The inventory measured .local/intelligence at 11,035,428 KiB, about 11.30 GB. Earlier reports, builds, existing assets and the stable checkout are outside the removal proposal. The three weights total 10,603,959,200 bytes. Including the pinned source archive and the published size of the installed CMake wheel gives 10,697,750,720 bytes of nominal payload. Network transfer overhead, partial retries and metadata were not metered. [Source manifest](protocol.md) · [Model revisions and hashes](../../../Tests/Intelligence/models.json)

## Proposed removals only after approval

| Path | Size | Consequence and recovery |
|---|---:|---|
| .local/intelligence/models/gemma-4-E2B_q4_0-it.gguf | 3,349,516,256 bytes | Remove when the pilot is closed. E2B failed quality checks. A future rerun needs the pinned download. |
| .local/intelligence/models/gemma-4-E4B_q4_0-it.gguf | 5,154,941,280 bytes | First weight to retire under storage pressure. E4B triggered deferral and cannot be rerun without the pinned file. |
| .local/intelligence/models/granite-4.1-3b-Q4_K_M.gguf | 2,099,501,664 bytes | Keep through result review if desired. Removing it affects only Granite experiments. Re-fetch the exact revision if still available. |
| Nine new .build/acceptance.* suites listed individually in the local proposal | 2,583,780 KiB | Remove only these nine after checking they are unmounted and no longer needed. This loses raw fictional QA artifacts including sealed test vaults. Reruns create new identities and timings. Never use a wildcard or touch keychain entries. |
| .local/intelligence/downloads/llama.tar.gz | 40,336 KiB | Archive redundant while extracted source remains. Download again from the pinned commit if necessary. No partial GGUF remains. |
| .local/intelligence/speech | 3,420 KiB | Synthetic audio and raw transcription. The scripts, text and scores remain in Git. Regeneration depends on having the same voice and Whisper. |
| .build/b2/modules | 30,944 KiB | Swift module cache. Future compilation recreates it. |
| .build/b2/previews | 524 KiB | Local thumbnails. The six full screenshots are preserved. |
| .build/b2/preserve | 820 KiB | Rebuild the standalone preservation test with preserve.sh. |

QA and scratch alone account for 2,659,824 KiB or **2.72 GB**. Including all weights gives a nominal **13.33 GB**. If no more local comparisons are planned, the entire .local/intelligence/runtime (633,832 KiB) is optional too, bringing the nominal total to **13.98 GB**. These are additive estimates before APFS sharing, clones and sparse allocation. Do not sum nested rows. No model file is needed to run build 9.

## Keep for reproducibility or operation

- The runtime contains the signed worker and objects in build (140,776 KiB), llama.cpp-7b923e60af99239b876f33c192b736623ab573cf (215,676 KiB), private CMake install uv-tools (138,112 KiB), uv-cache (138,544 KiB), and comparison programs and source (740 KiB). The Metal scratch directory measured zero. Removing the runtime disables replay tools until rebuilt. No globally installed dependency needs removal.
- Keep .local/intelligence/results (1,724 KiB), logs (460 KiB) and manifests (208 KiB at inventory time, before adding the proposal). These preserve resumable work and failure evidence. The local inventory and logs can grow slightly after the snapshot.
- Keep .build/Experiments/3.2A/Hushmind Lab.app (160,964 KiB), .build/b1/prior (161,448 KiB), .build/b2/prior (160,872 KiB) and .build/b2/retained-qa (163,944 KiB). Rebuilding an ad-hoc binary can change its identity. Preserve the existing development caches and QA app. The canonical signed app contains its own speech assets. Preserve .local/models/ggml-base.bin (147,951,465 bytes) and .local/whisper-cli (8,171,976 bytes) for future builds and tests.
- Never remove a personal journal, recording, key, preference or existing development asset in this cleanup. Disposable compiler scratch and isolated unit fixtures followed the existing test harness lifecycle. The proposal excludes those transient files.
