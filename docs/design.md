# Hushmind visual language

Warm paper and deep graphite give the reading column a fixed, high-contrast ground. A soft accent gradient belongs in the margin behind the controls. Iris, Moss, Ember, and Tide each have separate light and dark colors for readable controls. New entries arrive as individual dated passages. A narrow date edge, a serif reading face, and monospaced times let the user scan without needing to name or file anything.

The recorder opens as a compact voice and text control. It expands from the same top edge when the microphone wakes up and adds a rolling strip of actual microphone levels, a clock, pause, and save. The strip becomes still when paused and is absent at rest. The panel and controls use native macOS Liquid Glass. Reduced transparency replaces the recorder shell with solid paper and removes the ambient tint. Reduced motion makes panel resizing immediate.

The interaction references emphasize distinct controls, keyboard focus, material that responds to the pointer, and no render loop at rest. The project adopts those principles through the platform APIs.

- [Liquid Glass UI reference](https://liquidglass.onemorethink.dev/)
- [Liquid Glass UI component guidance](https://liquidglass.onemorethink.dev/docs/ai)
- [Applying Liquid Glass to custom SwiftUI views](https://developer.apple.com/documentation/swiftui/applying-liquid-glass-to-custom-views)

## Read and correct

The [automatic workflow](milestone-3.2b.1.md) uses a dated reading column and preserves paragraph breaks. Command–Return saves and closes capture. Entry Actions holds original text, the legacy archive and privacy. Escape closes the editor. The Tasks page separates due dates from alerts and links directly to evidence. Moodlets labels inferred observations and offers corrections alongside manual logs. Keep the same paper, accent and reduced effects across all three surfaces.

## Native appearance and keyboard checks

The visual fixture runs the shipping SwiftUI views and the same floating AppKit panel on macOS 27.2.1. It uses fictional entries, a deterministic level signal, and separate appearance preferences. The screenshots under `screenshots/app` come from the integrated app. The images linked here are from the isolated fixture.

| Appearance | Journal | Recorder |
| --- | --- | --- |
| Warm light with Iris | [Journal](screenshots/journal-light.png) | [Ready](screenshots/recorder-ready-light.png), [recording](screenshots/recorder-light.png) |
| Graphite with Moss | [Journal](screenshots/journal-dark.png) | [Recording](screenshots/recorder-dark.png), [paused](screenshots/recorder-paused-dark.png) |
| Graphite with both effects reduced | [Journal](screenshots/journal-accessibility.png) | [Recorder](screenshots/recorder-accessibility.png) |

Each run posted Return, Command–P and Command–Return into the native window. The controls started capture, paused it, saved a fixture entry, and hid the panel. Another app was frontmost when Quick Capture opened in all three runs. The labels and controls stayed readable in the resulting captures. An independent fixture launch restored Graphite and Moss. The accessibility run injected both SwiftUI environment settings and verified the solid appearances visually. A VoiceOver walkthrough and changes through macOS System Settings remain unverified.

With the light journal visible after saving, the recorder hidden, and the fixture’s input polling suspended, `top` reported 0.0% fixture CPU across five consecutive one-second samples following the initial sample. This measures the fixture process during that idle interval.

Run from the repository root on a Mac with an active desktop. The capture command writes only the fixture windows to the screenshot paths above.

```sh
Tests/Visual/build.sh
Tests/Visual/capture.sh
```
