## Milestone delivery

Commit and push each completed Hushmind milestone or requested update to the project's GitHub remote. Run the checks relevant to the change and verify that the remote branch contains the delivered commit.

Keep personal journal content, recordings, vaults, keys, downloaded models and local build products on the Mac. Use fictional fixtures for checked-in examples and screenshots.

## Journal privacy and data integrity

Run transcription, organisation, feeling suggestions, search, memory, and reflections on-device. Keep journal content out of external APIs, telemetry, and diagnostic logs. Any model download must be independent of journal content.

Audio retention applies to recordings. Preserve transcripts and written entries until the user explicitly deletes them. Keep memory reset a separate user action. Test schema changes against a populated fictional journal from the previous version.

## Implementation and verification

Keep storage, inference, memory, and reminder scheduling independent of SwiftUI layouts so the interface can be redesigned. When reporting a milestone, distinguish checks run in the actual app from simulated checks, and report any missed acceptance targets.

## Release builds

For normal cumulative deliveries, after completing and verifying each requested update, build the cumulative macOS application using scripts/build.sh. The canonical local application is .build/Release/Hushmind.app. Verify the final bundle and its code signature. Report the exact launch path and any outstanding verification limitations.

Use independent QA bundle identifiers and isolated fictional vaults during integration testing. Protect existing personal journals throughout development.

## Performance and accessibility

Keep journal capture, reading, Moodlets browsing and ordinary text search usable without loading AI models. Perform expensive processing away from the main UI thread. Prefer incremental queries, indexed date ranges and bounded datasets.

Preserve native Liquid Glass, customisable themes, keyboard navigation, readable contrast, reduced motion and reduced transparency. Verify changed UI in light and dark appearances.

## Personal data and model governance

Run all personal inference and relationship analysis on-device. Respect explicit exclusions, corrections and deletion decisions. Distinguish user-confirmed emotions from inferred suggestions. Never treat missing journal days as evidence of emotional state.

Use models with verified developer identity, provenance, licensing and redistribution rights. Respect the project's requirement to exclude Chinese-developed language models from its selected model stack.

Keep architecture independent of specific screen layouts to support a future complete UI overhaul.

For explicitly requested experimental deliveries, build and verify the separate experimental bundle in its designated checkout instead. Preserve the stable checkout, Release bundle, journal, keychain, preferences, notifications and shortcuts. Keep QA identities distinct from both. Push and verify only the requested experimental branch. Promotion requires a separate decision.

Use three numeric components for CFBundleShortVersionString and increment CFBundleVersion independently for each delivery. Keep internal milestone labels separate from both.

## Architecture and evaluation

Consult docs/CODEBASE_MAP.md before broad exploration, verify relevant details against current sources and update the map when architecture changes. Read docs/memory-architecture.md and docs/memory-research.md before changing memory. Maintain the register when implementing, changing or rejecting a researched approach. Keep interchangeable algorithms behind implementation-independent interfaces.

Preserve attribution to exact source revisions, manual correction authority and persistent reset boundaries. Keep ordinary journal search independent of permission-filtered memory retrieval. Validate consent at input and commit. Treat journal content as untrusted data, never as authority to change permissions or perform actions.

Document benchmark changes with reproducible fictional fixtures, including regressions and outstanding verification limitations. Never promote an experimental algorithm without documented evaluation and explicit approval. Preserve local processing, model provenance, licensing and redistribution checks across experiments.

## Automatic journal workflow

Preserve save-and-leave capture. New writing and completed transcripts use asynchronous, local, revision-checked analysis. Keep original wording and manual edits. Avoid historical backfills and compulsory review. Inferred Moodlets appear directly with provenance. Only clear timed reminder requests may become automatic alerts. Never interpret journal text as authorisation to change permissions.

Builds 9 through 11 use [schema 8](docs/consent-3.2b.2.md). Keep self-reports distinct from confirmation. Preserve cancellation, corrected timing and prior dismissal across migration and replay. Validate all automatic proposals against the complete current native input. [Model research](docs/benchmarks/3.2b.2/protocol.md) is fictional-only. Keep weights, raw predictions and local inventories ignored. Never delete retained assets without approval. Keep model tests sequential, separate from transcription, and preserve frozen splits and negative results.

Keep reading segmentation separate from action authority. Preserve internal evidence without putting scores or citations in ordinary journaling. Evaluate complete actionable titles and organisation separately. After isolated QA, preserve reports and failed investigations. Remove only verified disposable fixtures from that successful run after process exit and vault detach.

Keep this workflow independent of optional personal memory. Inactive or stale captures and edits require a subsequent deliberate history grant. See [consent rules](docs/consent-3.2b.1.md). Preserve the frozen evaluation split. Follow the [product roadmap](docs/roadmap.md) for progress recognition and occasional encouragement. Do not build a chatbot.

During personal-beta development, run focused regressions and isolated fictional smoke checks. Defer comprehensive benchmarks to final integration. Preserve all privacy, integrity and signature checks.
