#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h:h}"
dest="${1:?New fixture directory required}"
[[ ! -e "$dest" ]]
mkdir -p "$dest" "$dest/src"
for file in Sources/Core/Models.swift Sources/Storage/JournalStore.swift Sources/Review/{ReviewAnalysis,ReviewStore}.swift Sources/Reminders/ReminderStore.swift Sources/Moods/{MoodModels,MoodStore}.swift Sources/Memory/Memory{Models,Store*}.swift; do
    git show "ed8f1b693ca1ae85743e42e007c45e5ae5f93ead:$file" > "$dest/src/${file:t}"
done
cat > "$dest/src/Seed.swift" <<'SWIFT'
import Foundation
@main struct Seed {
    static func main() throws {
        let db = try JournalStore(root: URL(fileURLWithPath: CommandLine.arguments[1]))
        try db.saveText(id: UUID(), text: "An afternoon at the lighthouse.")
        try db.processAnalysis(db.nextAnalysis()!)
        try db.applyMemory(.block("reserved phrase"))
        try db.saveMood(MoodRecord(labels: ["Hopeful"], intensity: 4, note: "A fictional day.", entryID: nil))
        _ = try db.insertReminder(entryID: nil, source: "", title: "Check the lamps", due: Date().addingTimeInterval(86400))
    }
}
SWIFT
xcrun swiftc -swift-version 6 -module-cache-path .build/integrity-cache "$dest"/src/*.swift -o "$dest/seed"
"$dest/seed" "$dest"
[[ "$(sqlite3 -readonly "$dest/Journal.sqlite3" 'pragma user_version;')" == 10 ]]
