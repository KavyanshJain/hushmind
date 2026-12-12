#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
mkdir -p .build
scratch="$(mktemp -d "$PWD/.build/memory-integrity.XXXXXXXX")"
trap 'find "$scratch" -depth -delete' EXIT
mkdir "$scratch/v4" "$scratch/vault"
sources=(Sources/Core/Models.swift Sources/Moods/Mood{Models,Store}.swift
  Sources/Storage/JournalStore.swift Sources/Review/Review{Analysis,Store}.swift
  Sources/Reminders/ReminderStore.swift)
for name in "${sources[@]}"; do
  git show "4a46362036f2b9ef2878d036fa89ad751e6bb75d:$name" > "$scratch/v4/$(basename "$name")"
done
compiler=(xcrun swiftc -swift-version 6 -module-cache-path "$PWD/.build/integrity-cache")
"${compiler[@]}" "$scratch"/v4/*.swift Tests/MemoryIntegrity/SeedV4.swift -o "$scratch/seed"
"$scratch/seed" "$scratch/vault"
"${compiler[@]}" "${sources[@]}" Sources/Memory/Memory{Models,Store*}.swift \
    -D MEMORY_INTEGRITY_TEST Tests/MemoryIntegrity/Checks.swift -o "$scratch/checks"
check_v4() {
  local result
  result="$(sqlite3 "$scratch/vault/Journal.sqlite3" "
      PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
      SELECT count(*) FROM entries; SELECT count(*) FROM journal_tasks;
      SELECT count(*) FROM sqlite_master WHERE name LIKE 'memory_%';
      SELECT count(*) FROM pragma_table_info('journal_tasks') WHERE name='created_at';")"
  [[ "$result" == $'4\nok\n3\n2\n0\n0' ]]
}
check_v4
"$scratch/checks" "$scratch/vault" denied
check_v4
status=0
"$scratch/checks" "$scratch/vault" interrupt || status=$?
[[ "$status" == 84 ]]
check_v4
echo "PASS v4 atomicity after failure and process death"
status=0
"$scratch/checks" "$scratch/vault" crash || status=$?
[[ "$status" == 85 ]]
"$scratch/checks" "$scratch/vault" verify
