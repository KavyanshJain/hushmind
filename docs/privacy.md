# Journal protection and retention

Hushmind uses an AES-256 encrypted APFS sparse disk image in the current user’s Application Support directory. Its randomly generated 256-bit unlock secret is stored as a local generic-password item in the login keychain. The app passes the secret to macOS DiskImages through a private pipe. A missing key stops the open operation. Restoring an encrypted journal requires its matching key.

The **Lab** vault lives in `~/Library/Application Support/app.hushmind.lab/Journal.sparsebundle`. The Lab build checks its own bundle identity before opening it. Its keychain service is `app.hushmind.lab.vault`. Stable uses a separate directory and service. See the [Memory controls and limits](memory-architecture.md) for reset, source restrictions and the scope of application-level forgetting. Its temporary mountpoint is `Open` inside that same directory. The directory and mounted root have mode 0700. The mounted filesystem contains the SQLite database, WAL and shared-memory sidecars, full-text index, recording staging files, and committed audio. SQLite query scratch space stays in memory. The recorder creates its raw WAV inside the vault, and the inference process uses the same volume as its working and temporary directory. The mounted volume has Spotlight indexing disabled and is excluded from backup traversal.

While the app is open, the volume is mounted and readable to processes with sufficient access to that user account. Closing the window leaves the menu-bar app running. Normal **Quit Hushmind Lab** finalizes an active recording as audio-only, stops the worker, closes the store and detaches the volume. A forced process termination can leave the volume mounted. Reopening Hushmind recognizes its own backing image, recovers interrupted jobs, and can seal the volume on quit. The login keychain, backups, screen capture, and access by other authorized local processes are part of the host security environment.

Journal editors and the search field disable system Writing Tools and automatic correction. The bundled speech helper runs in a separate process with network operations denied by a macOS sandbox profile. A missing helper or a failed inference leaves the recording available for retry. A model is opened only by an active job and the process exits after that job. User preferences contain appearance, retention, processing settings and the chosen model path. There is no account, remote inference client, journal-content telemetry, or runtime model downloader. Hushmind discards speech-engine diagnostic output and captures transcripts over a private pipe.

## Local model experiments

Build 9 uses Swift rules for entry processing. [Isolated inference](benchmarks/3.2b.2/protocol.md) is a development-only command processing fictional fixtures. The only model used for real capture remains local Whisper. [Schema 8](consent-3.2b.2.md) adds provenance and rechecks untouched pending alerts without new memory grants.

## Lab memory and older entries

Personal memory permission is separate from routine journal processing. A history grant covers entries already saved. Later paused or disabled inputs stay protected until a fresh grant. Enabling history is a separate choice, including after a reset or upgrade. You can link an individual older entry without turning on history. Revoking history hides records that rely on it. Explicit links remain available to manage, while protected sources remain outside analysis. Turning history back on cannot override an exclusion or erase a previous suppression decision.

On correction, deletion, rejection or forgetting, older automatic suggestions are restricted. Only explicitly reviewed, unrelated pending work can be kept at that decision. A new paraphrase can still evade wording filters. Build 12 only considers new eligible journal analysis jobs. Turning on history never scans the journal. Pausing, disabling or changing history invalidates outstanding progress permissions. No progress recognition runs on older builds’ entries. Editing, correcting or deleting a source can remove its linked records. Broad suppression clears all unconfirmed progress, including unrelated observations. The existing optional keep-list applies to eligible whole-entry quote work. No progress notifications are sent. A reset deletes saved personal memories and links while keeping journal content and restrictions. Read the [grant rules](consent-3.2b.1.md) before switching history on.

## Build 13 project context

The enabled journal can use current, permitted introductions and explicit aliases when associating progress. A source edit, exclusion or block can change the associations. A precise negative report can withhold a matching tentative event from internal progress queries. Confirmed wording remains under the writer’s control. The development Memory page still manages individual records. No automatic report authorizes encouragement. Changing a project name, date or source ID does not prove independence from a forgotten topic. The broad suppression fallback remains in force.

## Automatic entry processing and notifications

Local rules run on new journal text after save or transcription. Quotes, readings, inferred labels, tasks and the analysis queue stay in the vault. Exclusion cancels queued analysis, removes linked memories, inferred labels and untouched automatic tasks, and hides confirmed feelings. Manually changed tasks remain under user control. Deleting the source cascades to linked tasks. Transcripts and written text survive audio removal.

For an authorised reminder, macOS Notification Center receives a generic message, an opaque identifier and timing information so it can deliver while the vault is closed. The alert omits names, journal passages, feeling labels and task wording. Notification permission is independent of saving the task.

## Moodlets

The same mounted encrypted volume holds manual mood logs, label indexes and the timeline of inferred and confirmed feelings. The dashboard uses SQLite and calendar calculations. It never sends notes or labels to a model or notification service. New inferences keep distinct provenance. Excluding an entry removes those feelings from the timeline. Including it restores the confirmed choices. Dismissed suggestions stay dismissed.

Manual moods are independent records. An optional link provides navigation. Exclusion of a linked entry preserves the manual record, and deleting the entry clears the link while preserving the independently written note and labels. Deleting a manual log removes its label index rows and preserves the journal. Recording expiry has no effect on moods.

## Retention

The default is 30 days from recording. Custom positive day counts expire completed and audio-only recordings. Pending, failed and in-progress transcriptions keep their source for retry. The immediate setting removes audio after a successful transcript and keeps audio-only entries. Forever disables age expiry. Expiry runs at open, at a daily boundary while running, when settings change and after a transcription completes.

**Clear All Recordings** explicitly removes saved audio, including pending and failed recordings. It preserves each existing passage and the original transcript. A recording saved with no transcript or written words loses its only content if its audio is cleared or expires. Playback opens the selected recording on demand. Entry deletion removes its indexed text as well.

## Earlier stable checks on the reference Mac

A disposable keychain-backed vault was created, written, detached, unlocked and read again. The plaintext marker was unavailable at its mountpoint after detach, and a byte scan of the sealed sparsebundle found zero occurrences. `hdiutil isencrypted` reported encryption enabled. The app integration test also observed the database, WAL, SHM, staging and audio paths inside its separate encrypted fixture, recovered a pending job after quit, and preserved the source transcript through immediate audio removal.

The 30-minute network check sampled the helper and its native load-test host during inference; it observed zero IPv4/IPv6 sockets. Sampling cannot detect every possible short-lived socket. The separate denial probe checks that the inference profile actually rejects a loopback connection. Full-machine packet capture and physical network disconnection were not part of these measurements.
