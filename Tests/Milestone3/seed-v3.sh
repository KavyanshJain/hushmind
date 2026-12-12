#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
dest="${1:?Provide a new fixture directory}"
[[ ! -e "$dest" ]] || exit 1
source_dir="$(mktemp -d "$PWD/.build/mood-baseline.XXXXXX")"
mkdir "$dest"
for name in Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Review/{ReviewAnalysis,ReviewStore}.swift Sources/Reminders/ReminderStore.swift; do
    git show "e294ebf:$name" > "$source_dir/${name:t}"
done
xcrun swiftc -O -module-cache-path .build/module-cache "$source_dir"/*.swift Tests/Milestone3/SeedV3.swift -o "$source_dir/seed"
"$source_dir/seed" "$dest" .local/whisper.cpp-1.9.6/samples/jfk.wav
[[ "$(sqlite3 "$dest/Journal.sqlite3" 'pragma user_version;')" == 3 ]]
