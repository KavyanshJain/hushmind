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
    -D MEMORY_INTEGRITY_TEST Tests/MemoryIntegrity/{Checks,HistoryGrants,ObservationUpgrade}.swift -o "$scratch/checks"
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
mkdir "$scratch/fresh" "$scratch/v5" "$scratch/legacy"
"$scratch/checks" "$scratch/fresh" fresh
for name in "${sources[@]}" Sources/Memory/Memory{Models,Store,StoreSchema}.swift; do
  git show "1593fb3d5e3b5483228bdef133386719950370e1:$name" > "$scratch/v5/$(basename "$name")"
done
"${compiler[@]}" "$scratch"/v5/*.swift Tests/MemoryIntegrity/SeedV5.swift -o "$scratch/seed5"
"$scratch/seed5" "$scratch/legacy"
check_v5() {
  local result
  result="$(sqlite3 "$scratch/legacy/Journal.sqlite3" "
      PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
      SELECT count(*) FROM entries; SELECT count(*) FROM memory_records;
      SELECT history FROM memory_policy; SELECT count(*) FROM memory_jobs;
      SELECT count(*) FROM pragma_table_info('memory_policy') WHERE name='barrier';")"
  [[ "$result" == $'5\nok\n5\n2\n1\n1\n0' ]]
}
check_v5
"$scratch/checks" "$scratch/legacy" denied
check_v5
status=0
"$scratch/checks" "$scratch/legacy" interrupt || status=$?
[[ "$status" == 84 ]]
check_v5
echo "PASS v5 atomicity after failure and process death"
"$scratch/checks" "$scratch/legacy" v5

mkdir "$scratch/v6" "$scratch/previous" "$scratch/grants"
for name in "${sources[@]}" Sources/Memory/Memory{Models,Store,StoreSchema}.swift; do
  git show "dbcd724971e4568214e11aa0fafbb7b5c7c72099:$name" > "$scratch/v6/$(basename "$name")"
done
"${compiler[@]}" "$scratch"/v6/*.swift Tests/MemoryIntegrity/SeedV6.swift -o "$scratch/seed6"
"$scratch/seed6" "$scratch/previous"
check_v6() {
  local result
  result="$(sqlite3 "$scratch/previous/Journal.sqlite3" "
      PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
      SELECT count(*) FROM entries; SELECT count(*) FROM memory_records;
      SELECT history FROM memory_policy; SELECT count(token) FROM memory_jobs;
      SELECT count(*) FROM memory_manual_links; SELECT count(*) FROM review_feelings;
      SELECT count(*) FROM entries WHERE status='processing';
      SELECT count(*) FROM pragma_table_info('entries') WHERE name='memory_history_grant';
      SELECT count(*) FROM pragma_table_info('memory_policy') WHERE name='history_grant';
      SELECT count(*) FROM sqlite_master WHERE name IN ('declined_tasks','entry_analysis_jobs');")"
  [[ "$result" == $'6\nok\n8\n3\n1\n1\n1\n2\n1\n0\n0\n0' ]]
}
check_v6
"$scratch/checks" "$scratch/previous" denied
check_v6
status=0
"$scratch/checks" "$scratch/previous" interrupt || status=$?
[[ "$status" == 84 ]]
check_v6
echo "PASS v6 atomicity after failure and process death"
"$scratch/checks" "$scratch/previous" v6
"$scratch/checks" "$scratch/grants" grants

mkdir "$scratch/v7" "$scratch/automatic"
for name in "${sources[@]}" Sources/Memory/Memory{Models,Store,StoreSchema}.swift; do
  git show "ef7037bbf0abbf57b2d4134d2018ae381084c48f:$name" > "$scratch/v7/$(basename "$name")"
done
"${compiler[@]}" "$scratch"/v7/*.swift Tests/MemoryIntegrity/SeedV7.swift -o "$scratch/seed7"
"$scratch/seed7" "$scratch/automatic"
snapshot_v7() {
  sqlite3 "$scratch/automatic/Journal.sqlite3" "
      PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
      SELECT count(*) FROM pragma_table_info('review_feelings') WHERE name='self_reported';
      SELECT history,history_grant,barrier,consent_revision FROM memory_policy;
      SELECT count(*) FROM memory_suppressions; SELECT count(token) FROM memory_jobs;
      SELECT count(*) FROM entry_analysis_jobs; SELECT count(*) FROM task_lifecycle;
      SELECT id,due,alert,done,user_changed,auto_key FROM journal_tasks ORDER BY id;"
}
before="$(snapshot_v7)"
[[ "$before" == $'7\nok\n0\n'* ]]
"$scratch/checks" "$scratch/automatic" denied
[[ "$(snapshot_v7)" == "$before" ]]
status=0
"$scratch/checks" "$scratch/automatic" interrupt || status=$?
[[ "$status" == 84 ]]
[[ "$(snapshot_v7)" == "$before" ]]
echo "PASS v7 atomicity after failure and process death"
"$scratch/checks" "$scratch/automatic" v7

mkdir "$scratch/v8" "$scratch/build11"
for name in "${sources[@]}" Sources/Memory/Memory{Models,Store,StoreSchema}.swift; do
  git show "c33060e3a2dfa0d8e602e1d450bcafe8b1a7d425:$name" > "$scratch/v8/$(basename "$name")"
done
"${compiler[@]}" "$scratch"/v8/*.swift Tests/MemoryIntegrity/SeedV8.swift -o "$scratch/seed8"
"$scratch/seed8" "$scratch/build11"
snapshot_v8() {
  sqlite3 "$scratch/build11/Journal.sqlite3" "
    PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
    SELECT count(*) FROM pragma_table_info('entries') WHERE name='progress_consent';
    SELECT count(*) FROM sqlite_master WHERE name='memory_progress';
    SELECT * FROM memory_policy; SELECT * FROM entry_analysis_jobs;
    SELECT * FROM memory_records; SELECT * FROM journal_tasks; SELECT * FROM review_feelings;"
}
before="$(snapshot_v8)"
[[ "$before" == $'8\nok\n0\n0\n'* ]]
"$scratch/checks" "$scratch/build11" denied
[[ "$(snapshot_v8)" == "$before" ]]
status=0
"$scratch/checks" "$scratch/build11" interrupt || status=$?
[[ "$status" == 84 && "$(snapshot_v8)" == "$before" ]]
echo "PASS v8 atomicity after failure and process death"
"$scratch/checks" "$scratch/build11" v8

mkdir "$scratch/v9" "$scratch/build12"
for name in "${sources[@]}" Sources/Memory/Memory{Models,Store,StoreSchema,StoreProgress}.swift; do
  git show "6303ffb3759147a21461feec0ade7d3901b45d7e:$name" > "$scratch/v9/$(basename "$name")"
done
"${compiler[@]}" "$scratch"/v9/*.swift Tests/MemoryIntegrity/SeedV9.swift -o "$scratch/seed9"
"$scratch/seed9" "$scratch/build12"
snapshot_v9() {
  sqlite3 "$scratch/build12/Journal.sqlite3" "
    PRAGMA user_version; PRAGMA integrity_check; PRAGMA foreign_key_check;
    SELECT count(*) FROM pragma_table_info('memory_progress') WHERE name='project_key';
    SELECT count(*) FROM sqlite_master WHERE name='progress_disputes';
    SELECT * FROM memory_policy; SELECT * FROM entry_analysis_jobs;
    SELECT * FROM memory_progress; SELECT * FROM memory_records; SELECT * FROM journal_tasks; SELECT * FROM review_feelings;"
}
before="$(snapshot_v9)"
[[ "$before" == $'9\nok\n0\n0\n'* ]]
"$scratch/checks" "$scratch/build12" denied
[[ "$(snapshot_v9)" == "$before" ]]
status=0
"$scratch/checks" "$scratch/build12" interrupt || status=$?
[[ "$status" == 84 && "$(snapshot_v9)" == "$before" ]]
echo "PASS v9 atomicity after failure and process death"
"$scratch/checks" "$scratch/build12" v9
