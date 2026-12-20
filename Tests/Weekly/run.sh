#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/b14
xcrun swiftc -O -swift-version 6 -D WEEKLY_TEST -D PROGRESS_TEST -module-cache-path "$PWD/.build/integrity-cache" \
  Sources/Core/Models.swift Sources/Moods/Mood{Models,Store}.swift Sources/Storage/JournalStore.swift \
  Sources/Memory/Memory{Models,Store*}.swift Sources/Review/Review{Analysis,Store}.swift \
  Sources/Reminders/ReminderStore.swift Tests/Performance/ProcessMeter.swift Tests/Weekly/*.swift -o .build/b14/weekly
.build/b14/weekly "$@"
