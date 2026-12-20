#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build
scratch="$(mktemp -d "$PWD/.build/memory-suppression.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT
mkdir "$scratch/v5"
sources=(Sources/Core/Models.swift Sources/Moods/Mood{Models,Store}.swift
  Sources/Storage/JournalStore.swift Sources/Review/Review{Analysis,Store}.swift
  Sources/Reminders/ReminderStore.swift Sources/Memory/Memory{Models,Store*}.swift)
for name in "${sources[@]}"; do
  [[ "$name" == Sources/Memory/MemoryStoreProgress.swift || "$name" == Sources/Memory/MemoryStoreWeekly.swift ]] && continue
  git show "1593fb3d5e3b5483228bdef133386719950370e1:$name" > "$scratch/v5/$(basename "$name")"
done
compiler=(xcrun swiftc -O -swift-version 6 -module-cache-path "$PWD/.build/integrity-cache")
"${compiler[@]}" -D PRIOR_LAB "$scratch"/v5/*.swift Tests/MemoryIntegrity/Suppression.swift -o "$scratch/v5test"
"${compiler[@]}" "${sources[@]}" Tests/MemoryIntegrity/Suppression.swift -o "$scratch/v6test"
{
  "$scratch/v5test" v5
  "$scratch/v6test" default
  "$scratch/v6test" reviewed
} > "$scratch/results"
python3 - "$scratch/results" <<'PY'
import json, sys
with open(sys.argv[1]) as source:
    arms = [json.loads(line) for line in source]
print(json.dumps({"schema": 1, "unique_scenarios": 1, "arms": arms}, indent=2))
PY
