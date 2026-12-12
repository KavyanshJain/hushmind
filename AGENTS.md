## Milestone delivery

Commit and push each completed Hushmind milestone or requested update to the project's GitHub remote. Run the checks relevant to the change and verify that the remote branch contains the delivered commit.

Keep personal journal content, recordings, vaults, keys, downloaded models and local build products on the Mac. Use fictional fixtures for checked-in examples and screenshots.

## Journal privacy and data integrity

Run transcription, organisation, feeling suggestions, search, memory, and reflections on-device. Keep journal content out of external APIs, telemetry, and diagnostic logs. Any model download must be independent of journal content.

Audio retention applies to recordings. Preserve transcripts and written entries until the user explicitly deletes them. Keep memory reset a separate user action. Test schema changes against a populated fictional journal from the previous version.

## Implementation and verification

Keep storage, inference, memory, and reminder scheduling independent of SwiftUI layouts so the interface can be redesigned. When reporting a milestone, distinguish checks run in the actual app from simulated checks, and report any missed acceptance targets.

## Release builds

After completing and verifying each requested update, build the cumulative macOS application using scripts/build.sh. The canonical local application is .build/Release/Hushmind.app. Verify the final bundle and its code signature. Report the exact launch path and any outstanding verification limitations.

Use independent QA bundle identifiers and isolated fictional vaults during integration testing. Protect existing personal journals throughout development.

## Performance and accessibility

Keep journal capture, reading, Moodlets browsing and ordinary text search usable without loading AI models. Perform expensive processing away from the main UI thread. Prefer incremental queries, indexed date ranges and bounded datasets.

Preserve native Liquid Glass, customisable themes, keyboard navigation, readable contrast, reduced motion and reduced transparency. Verify changed UI in light and dark appearances.

## Personal data and model governance

Run all personal inference and relationship analysis on-device. Respect explicit exclusions, corrections and deletion decisions. Distinguish user-confirmed emotions from inferred suggestions. Never treat missing journal days as evidence of emotional state.

Use models with verified developer identity, provenance, licensing and redistribution rights. Respect the project's requirement to exclude Chinese-developed language models from its selected model stack.

Keep architecture independent of specific screen layouts to support a future complete UI overhaul.
