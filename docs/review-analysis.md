# Offline entry review analysis

Hushmind uses rules checked into [ReviewAnalysis.swift](../Sources/Review/ReviewAnalysis.swift) to analyze English journal entries. The implementation uses Swift and Foundation regular expressions and calendar arithmetic on the Mac. It adds zero model bytes, requires no download, and makes no network calls. Wi-Fi can remain off throughout analysis. The analyzer receives the entry text, its creation date, and a calendar. It returns suggested passages, feelings, and reminders for the app to present for review.

Passages keep their original wording, case, punctuation, and order. A small set of first-person expressions helps identify separate clauses in unpunctuated transcripts. Direct accounts of completed actions can appear under Accomplishment. Explicit plans are Intentions, hedged actions are Possibilities, and other text stays under Note. Directly expressed English feeling words can produce suggestions with their supporting quotes. Negated, uncertain, conditional, quoted, and corrected statements are handled conservatively. Clear self-corrections can withdraw a suggestion from the preceding passage. The supported wording is deliberately limited and some genuine feelings and actions will stay under Note. Paraphrases and feelings that require inference are outside this analyzer's scope.

An explicit action such as “I plan to call Sam” can also suggest a reminder with a time to choose. An explicit request such as “Remind me tomorrow at eleven AM to send Maya the draft.” keeps the full request as evidence and extracts “send Maya the draft” as the title. A proposed date uses the entry's creation date and the supplied calendar. Supported time phrases include today or tomorrow with an explicit clock time, the day after tomorrow, a bare weekday, a date written as YYYY-MM-DD, and some offsets in minutes or hours. English number words are supported in clock times. Noon means 12:00 and midnight means 00:00 on the named day. A missing AM or PM on a clock hour from 1 through 12, a vague time, a date that has passed by entry creation, a skipped or repeated local hour, or unsupported wording leaves the date for the user to choose. The app handles approval and scheduling separately.

## Standalone verification

```sh
Tests/ReviewAnalysis/run.sh --measure
```

The optimized checks use fictional text and exercise the same analyzer compiled into the app. They cover typed and unpunctuated written fixtures, exact source quotes, review classifications, ambiguous and past reminder times, quoted requests, corrections, and daylight-saving changes. The dictated fixture is supplied as text.

Measurements came from one warm run on an Apple M5 MacBook Air with 16 GB of memory and macOS 27.2.1.

| Fictional workload | Runs | Median | p95 |
| --- | ---: | ---: | ---: |
| 141-byte acceptance entry | 500 | 0.048 ms | 0.051 ms |
| 18,175-byte repeated entry fixture | 50 | 5.645 ms | 5.865 ms |

The standalone executable including the test harness was 295,584 bytes. Its process peaked at 21.73 MiB RSS and reached 15.38 MiB sampled physical footprint. The process measurements include Foundation, the test harness, and its fixtures. Timings cover analysis and calendar resolution with warmed rules. App launch, storage, SwiftUI rendering, and speech transcription have separate verification.
