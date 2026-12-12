#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build/memory-ops
xcrun swiftc -O -swift-version 6 -module-cache-path .build/module-cache \
    Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Memory/Memory{Models,Store*}.swift \
    Sources/Review/{ReviewAnalysis,ReviewStore}.swift Sources/Reminders/ReminderStore.swift \
    Sources/Moods/{MoodModels,MoodStore}.swift Tests/Performance/ProcessMeter.swift \
    Tests/MemoryPerformance/Operations.swift -o .build/memory-ops/operations
for n in 50000 100000; do
    .build/memory-ops/operations "$n" | tee ".build/memory-ops/$n.json"
done
