#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
out=.build/density
mkdir -p "$out"
xcrun swiftc -D DENSITY_TEST -O -swift-version 6 -module-cache-path .build/density/cache \
    Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Memory/Memory{Models,Store*}.swift \
    Sources/Review/{ReviewAnalysis,ReviewStore}.swift Sources/Reminders/ReminderStore.swift \
    Sources/Moods/{MoodModels,MoodStore}.swift Tests/Performance/ProcessMeter.swift \
    Tests/App/DensityFixture.swift Tests/MemoryPerformance/Density.swift -o "$out/measure"
if [[ "${1:-}" == build ]]; then exit 0; fi
for entries in 50000 100000; do
    for records in 4000 25000 "$entries"; do
        echo "Measuring $entries / $records"
        "$out/measure" "$entries" "$records" > "$out/$entries-$records.json"
    done
done
