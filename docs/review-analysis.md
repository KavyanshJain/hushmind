# Local entry analysis in Lab build 11

Writing and completed speech share [EntryAnalyzing](../Sources/Review/ReviewAnalysis.swift). The foreground saves without waiting for the analyzer. A short-lived utility task reads up to eight jobs per batch, refreshes the journal, Moodlets and reminders and drains any additional requests. The worker exits when empty. A save racing that exit schedules another pass. No resident inference service is required.

[Schema 8](../Sources/Review/ReviewStore.swift) enqueues live input in the same transaction as its text. Old entries, bulk imports and recovered audio without a live ticket stay outside this queue. A job has an entry ID and random token. The worker snapshots the revision and analyzes outside the database lock. The transaction consumes a matching token only for a live, included entry with matching text, time, capture zone, kind and revision. On failure or cancellation the transaction rolls back. Reopening replays unfinished work. An edit rotates the token and clears stale automatic outputs. Deletion and exclusion invalidate outstanding work. Long-term memory permissions and reset remain separate.

## Reading

Preserve intentional written layout. On dictation the rules can split high-confidence clauses, remove some leading or trailing hesitations, capitalise the first letter and pronoun, and add punctuation and paragraph breaks around explicit topic changes. Otherwise they retain the original. They do not summarise, translate or manufacture headings. Long run-ons, sarcasm, unclear speakers and multilingual speech remain difficult.

Build 10 separates reading-only boundaries from the clauses used for extraction. It can also punctuate unformatted writing. Topic cues and new plans separate paragraphs. After four thoughts, disjoint sets of longer words can suggest a boundary. Lists, existing layout, quoted passages and common literal content stay intact. Text-only Whisper output contains no pause durations. See [everyday evaluation](milestone-3.2b.3.md).

Original text, current user text and a disposable reading copy have distinct roles. Source evidence uses saved text. Automatic work cannot overwrite a manual edit. Use **Entry Actions → Original Wording** (or **Original Transcript**) and **Use original in editor** to stage a restoration. Cancel to leave saved text untouched. The reader and Moodlets use the reading copy if available. Entry Actions exposes the original and any previously saved legacy organisation. Prefix search indexes both the current text and original. Case, punctuation and removed fillers in the rule-based reading do not require a new search document. Legacy archived organisation is viewable separately and has no independent search index. A model introducing new terms will need its own revision-bound search representation.

## Actions and feelings

The native analyzer distinguishes explicit reports and completion within one clause. Partial or resumed activity stays an evaluation candidate. A correction can replace the clock on a prior explicit alert when the resulting local time is unambiguous. Withdrawals and examples invalidate earlier requests. An edited or deleted entry cancels the current drain and pending work resumes under fresh token checks.

A coordinated commitment can yield several actions with the original clause as evidence. A corrected noun can inherit a day from an immediately preceding matching silent plan only with explicit contrast and restatement. English month dates use the capture year unless supplied. Activity and decision candidates remain ephemeral. Only completion counts persist alongside the reading. No activity changes the completion state of a task.

Build 11 recognises a limited set of self-reported life events including graduation, promotion and obtaining a qualification or job. First-person past tense alone cannot establish completion. Imagination, reversals and contradictory statements can suppress a claim. An unfinished task can still have meaningful partial work. Reports of stopping midway can be progress evidence. See the [validation results](milestone-3.2b.3.1.md).

See [native validation and provenance](consent-3.2b.2.md) and [local model findings](milestone-3.2b.2.md).

The rules recognise a limited set of personal commitments, events, completed activities and affirmative first-person feelings. Completion counts are local entry metadata. They do not close other tasks or create personal memories. Automatic notification intent requires a supported future time and explicit request. Use the capture time zone, preserve exclusive deadlines and abstain on competing times, DST gaps or folds. The OS sees generic alert text and an opaque identifier. See [Tasks](reminders.md).

Task identity uses source entry and a normalised action title, with separate slots for distinct exact times. A specific reminder wins over a bare plan. Saved user changes, completion and cancellation constrain replay. Lexical matching can miss paraphrases. The store accepts at most 64 task and 32 feeling candidates per output and requires matching source text.

New inferred observations share the existing timeline under a unique ID. Old pending suggestions stay hidden. Explicit corrections save the label as confirmed while retaining the original suggestion key. Dismissed records block recurrence. Manual logs keep their own source and date. Editing an entry invalidates transient inference, while human decisions survive. Calendar, charts and history read the same index. Missing days stay empty.

## Reproduction

Run `Tests/ReviewAnalysis/run.sh --automatic`, `Tests/EntryUnderstanding/run.sh check` and `Tests/Reminders/run.sh`. The [report](milestone-3.2b.1.md) describes the independent histories, comparison and native checks. The old on-demand APIs remain for historical compatibility tests. The ordinary review interface has been retired.
