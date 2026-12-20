#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/b13
xcrun swiftc -O -swift-version 6 -D PROGRESS_TEST -D CONTEXT_TEST -module-cache-path "$PWD/.build/integrity-cache" \
  Sources/Core/Models.swift Sources/Moods/Mood{Models,Store}.swift Sources/Storage/JournalStore.swift \
  Sources/Memory/Memory{Models,Store*}.swift Sources/Review/Review{Analysis,Store}.swift \
  Sources/Reminders/ReminderStore.swift Tests/Performance/ProcessMeter.swift Tests/Progress/*.swift Tests/Context/*.swift -o .build/b13/progress
.build/b13/progress "$@"
