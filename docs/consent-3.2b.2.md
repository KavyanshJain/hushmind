# 3.2B.2 · Observation sources and pending alerts

Schema 8 adds one flag to `review_feelings`. The upgrade keeps the [v7 history grants](consent-3.2b.1.md), reset epoch, suppression barriers, blocks, manual links and pending work. It neither grants Memory permission nor starts memory extraction. Normal capture and analysis remain independent of Memory. A vault upgraded to schema 8 requires a compatible Lab build. Earlier builds reject the newer schema.

## How Moodlets identifies a source

| What appears | Evidence |
|---|---|
| Manual log | The user saved a separate mood log, optionally linked to a journal entry. |
| Detected in your own words | The native rules found an affirmative first-person report. The observation is automatic and remains unconfirmed. |
| Inferred from journal | A previously visible automatic suggestion lacks evidence of the newer classification. |
| Confirmed feeling | The user confirmed the original proposed label, ignoring case and surrounding whitespace. |
| Edited feeling | The user confirmed a label different from the stored suggestion. |

[The store](../Sources/Moods/MoodStore.swift) reads the current label and the retained suggestion together. Changing the label back to the suggestion displays it as confirmed. The original automatic source flag remains separate from the decision. Existing hidden proposals stay hidden, dismissed labels stay suppressed and the migration never reclassifies a historical journal passage. The legacy `isInferred` convenience property covers both kinds of unconfirmed automatic observations. The UI uses `provenance`.

## Automatic action limits

[ReviewStore](../Sources/Review/ReviewStore.swift) runs native rules once on the ordinary save path, outside the write lock. Independently supplied proposals require a fresh native pass on the complete saved input. Only native matches can supply tasks, feelings and completion evidence. The native reading wins over any proposed rewrite. Completion counts use up to 64 distinct supported quotes from the first 64 candidates. It prevents a copied quote, altered clock or third-party statement from independently granting authority. The transaction checks the job token, source revision, words, date, type, time zone and exclusion again. An unknown capture zone cannot authorize an automatic alert. An earlier declined time slot remains suppressed when a later edit removes the other time slots. Matching still depends on the normalized title and time. A paraphrase can escape that match.

On a **v7 upgrade only**, the store checks source entries for future, open, unchanged automatic alerts before the reminder center attaches. It creates no tasks and queues no historical analysis. A unique corrected request must keep the action and extend its original quote with the correction. A supported future replacement updates the existing task and its evidence, subject to duplicate and dismissal checks. A withdrawn, ambiguous or unsupported alert is disabled. Its existing task and original due date remain available for inspection. This may leave an obsolete silent task. Manual, edited, completed, past and already silent tasks are left alone.

[ReminderCenter](../Sources/Reminders/ReminderCenter.swift) reconciles pending and delivered notifications after the vault opens. The database transaction cannot recall a banner that macOS already displayed, stop a notification before the upgrade runs, or change system permission. The migration's one-time cost scales with the number and length of entries supporting pending automatic alerts.

## Reproduction

Run [Tests/MemoryIntegrity/run.sh](../Tests/MemoryIntegrity/run.sh) from the Lab checkout. It builds [a fictional v7 fixture](../Tests/MemoryIntegrity/SeedV7.swift) from pinned commit `ef7037bbf0abbf57b2d4134d2018ae381084c48f`, denies the final version write, terminates a writer at that step, compares pre-upgrade state after each interruption and retries. [The checks](../Tests/MemoryIntegrity/ObservationUpgrade.swift) cover consent, suppressed wording, pending jobs, mood sources, edits, dismissal, revised alerts, declined slots, forged proposals, reopen and SQLite integrity. These are storage checks. They do not exercise macOS notification delivery or the SwiftUI editor.
