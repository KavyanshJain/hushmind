#!/bin/bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/private/tmp}/hushmind-storage.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT

xcrun swiftc -O -swift-version 6 \
  -module-cache-path "$scratch/ModuleCache" \
  "$repo/Sources/Core/Models.swift" \
  "$repo/Sources/Moods/MoodModels.swift" "$repo/Sources/Moods/MoodStore.swift" \
  "$repo/Sources/Storage/JournalStore.swift" "$repo"/Sources/Memory/Memory{Models,Store*}.swift "$repo/Sources/Review/ReviewAnalysis.swift" \
  "$repo/Sources/Review/ReviewStore.swift" "$repo/Sources/Reminders/ReminderStore.swift" \
  "$repo/Tests/Storage/StorageChecks.swift" \
  -o "$scratch/storage-checks"
"$scratch/storage-checks" "$@"
