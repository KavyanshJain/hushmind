#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/private/tmp}/hushmind-moods.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT

xcrun swiftc -O -swift-version 6 -module-cache-path "$scratch/ModuleCache" \
  "$repo/Sources/Core/Models.swift" "$repo/Sources/Storage/JournalStore.swift" "$repo"/Sources/Memory/Memory{Models,Store*}.swift \
  "$repo/Sources/Review/ReviewAnalysis.swift" "$repo/Sources/Review/ReviewStore.swift" \
  "$repo/Sources/Reminders/ReminderStore.swift" "$repo/Sources/Moods/MoodModels.swift" \
  "$repo/Sources/Moods/MoodStore.swift" "$repo/Tests/Moods/MoodChecks.swift" \
  -o "$scratch/mood-checks"
"$scratch/mood-checks" "$@"
