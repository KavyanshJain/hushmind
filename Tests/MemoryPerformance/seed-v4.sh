#!/bin/zsh
# Compile the reviewed v4 sources to avoid reconstructing a legacy journal with v5 DDL.
set -euo pipefail
cd "${0:A:h:h:h}"
dest="${1:?New fixture directory required}"
[[ ! -e "$dest" ]]
mkdir -p .build
source_dir="$(mktemp -d "$PWD/.build/v4.XXXXXX")"
for file in Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Review/{ReviewAnalysis,ReviewStore}.swift Sources/Reminders/ReminderStore.swift Sources/Moods/{MoodModels,MoodStore}.swift Tests/Storage/StorageChecks.swift; do
    git show "4a46362036f2b9ef2878d036fa89ad751e6bb75d:$file" > "$source_dir/${file:t}"
done
xcrun swiftc -O -swift-version 6 -module-cache-path .build/module-cache "$source_dir"/*.swift -o "$source_dir/seed"
"$source_dir/seed" populate "$dest"
[[ "$(sqlite3 -readonly "$dest/Journal.sqlite3" 'pragma user_version;')" == 4 ]]
