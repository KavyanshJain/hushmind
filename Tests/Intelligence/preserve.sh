#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
xcrun swiftc -swift-version 6 -O -module-cache-path "$PWD/.build/b2/modules" \
  Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Memory/Memory{Models,Store*}.swift \
  Sources/Review/Review{Analysis,Store}.swift Sources/Reminders/ReminderStore.swift \
  Sources/Moods/Mood{Models,Store}.swift Tests/Intelligence/Preservation.swift -o .build/b2/preserve
.build/b2/preserve Tests/Intelligence/Corpus/{development,validation,evaluation}.json
