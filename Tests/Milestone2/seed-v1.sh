#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
dest="${1:?Provide a new fixture directory}"
[[ ! -e "$dest" ]] || { print -u2 'Fixture directory already exists'; exit 1; }
mkdir -p "$dest" .build/m2-legacy
for name in Sources/Core/Models.swift Sources/Storage/JournalStore.swift; do
    git show "6890b1b:$name" > ".build/m2-legacy/${name:t}"
done
xcrun swiftc -O -module-cache-path .build/module-cache .build/m2-legacy/{Models,JournalStore}.swift Tests/Milestone2/SeedLegacy.swift -o .build/m2-legacy/seed
.build/m2-legacy/seed "$dest" .local/whisper.cpp-1.9.6/samples/jfk.wav
[[ "$(sqlite3 "$dest/Journal.sqlite3" 'pragma user_version;')" == 1 ]]
