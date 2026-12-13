# Hushmind Lab for Mac · 3.2A.1 experiment

Hushmind is a private voice and written journal for Apple silicon Macs running macOS 26 or later. Capture a thought without a title or category. Reopen it whenever you want to organise your words, name a feeling or set a reminder. The release app in this workspace includes the multilingual speech model.

## Launch

This checkout builds **Hushmind Lab 0.3.2 (7)**. Launch it from the experimental worktree. Use fictional entries for testing. Keep the stable journal in its own app. The two apps can remain installed side by side.

```sh
open ".build/Experiments/3.2A/Hushmind Lab.app"
```

The first launch creates an encrypted local journal and its login-keychain item. Hushmind stays available in the menu bar after the journal window closes. **Quit Hushmind Lab** closes the vault.

| What you want to do | How |
| --- | --- |
| Capture from another app | Choose **Quick Capture** from the Lab menu bar item, then press **Return** to record. Allow microphone access when macOS asks. |
| Pause or resume | Press **Command–P** in the recorder. |
| Save and return | Press **Command–Return**. The panel closes after the recording commits. Its transcript appears in the journal as soon as the local job finishes. |
| Keep audio without processing | Choose **Options → Save Audio Only**. Open the entry to play it or request a transcript later. |
| Write | Press **Command–N** in the journal, or choose **Write** in Quick Capture. **Command–Return** saves. |
| Search and edit | Press **Command–F**, enter a word or prefix, then open a result. Edit the passage and save. The original remains available. |
| Review an existing entry | Open the journal, search for a phrase and choose **Review entry** on the result. Generate a review to see the local suggestions. |
| Add a manual task | Choose **Tasks → New Task**, enter a title and time, and select **Add Task**. |
| Save an appointment | Write “meeting with Alex at 11am today” and save. Confirm the offered time or choose a future one. Cancelling keeps the journal entry. |
| Set a reminder | From a review, choose a suggested reminder, edit its wording and time, and confirm. Open **Tasks** to snooze, reschedule, complete or return to the source passage. |
| Log a mood | Choose **Moodlets → Log Mood** or press **⇧⌘M** in Moodlets. Select one or more labels, add your own, and save. A note, intensity and journal link are optional. To backdate, select a past day in Calendar and check the date in the editor heading. Insights starts new logs at the current time. |
| Explore a day | Pick a day under **Calendar** to read its moods and journal entries. Use **Show Journal** to see entry counts. |
| Browse all moods | Choose **Calendar → History**. Use **Previous** and **Next** to page through all dates. A filtered list offers **All History**. |
| Explore a period | Choose **Insights**, pick a date range and select a mood to see the records behind its count. |
| See confirmed feelings | Open **Moodlets** in the journal. Accept or rename feelings in each entry’s review. Excluding an entry hides its review and confirmed Moodlets until you include it again. Existing tasks and original text are preserved. |
| Manage Memory | Open **Memory** to save a thought or link journal passages. Use **⇧⌘M** to create, **⌘F** to search, and the privacy controls to pause, block or reset. |
| Personalize | Open **Settings** to choose warm light, graphite, an accent, audio retention, a local model, or pause processing. |

Lab leaves the stable global recording shortcut alone. If microphone access is denied, use **Write** or enable Hushmind Lab in System Settings. Memory is manual in this experiment. Editing or excluding an entry removes its linked memories. A memory reset also removes manual memories and restricts older history. Selecting an older entry as evidence grants access for that memory alone. Earlier Lab links may be hidden after upgrading until you explicitly permit history. **Edit** updates wording. **Correct** records a correction while preserving the original journal entry. Read the [maintenance guide](docs/milestone-3.2a.1.md) and [eligibility matrix](docs/consent-3.2a.1.md) before testing.

## Rebuild

The Xcode project and shared Hushmind scheme are included. On a fresh checkout, install the command-line tools for an Xcode with the macOS 26 or newer SDK and have CMake or uv available. The first command downloads the pinned speech source and model and builds the helper. Local journal processing uses the installed assets.

```sh
scripts/speech-setup.sh
scripts/build.sh
open ".build/Experiments/3.2A/Hushmind Lab.app"
```

After adding or removing source files, regenerate the Xcode project with `xcodegen generate`. The supplied build is ad-hoc signed for personal use on this Mac. Public distribution and notarization are later milestones.

## Lab verification

[Code map](docs/CODEBASE_MAP.md) · [Architecture](docs/memory-architecture.md) · [Research register](docs/memory-research.md) · [Evaluation](docs/memory-evaluation.md) · [Benchmarks](docs/benchmarks/memory-3.2a.md) · [Engineering log](docs/development/3.2a-progress.md)

## Earlier stable documentation

Release paths, identifiers and global shortcuts in these historical guides apply to the stable app.

- [Moodlets, screenshots and measurements](docs/moodlets.md)
- [Protection, retention and recovery](docs/privacy.md)
- [Everyday journaling and Milestone 2 checks](docs/milestone-2.md)
- [Mac acceptance and load measurements](docs/verification.md)
- [SQLite fixtures and search timings](docs/storage.md)
- [Local speech, model provenance and language evaluation](docs/speech.md)
- [Themes and keyboard controls](docs/design.md)
- [Warm light and graphite screenshots](docs/screenshots/appearances.jpg)
