import Foundation

// Exercise real SQLite transactions with scripted transcripts. No microphone,
// speech recognition, NotificationCenter or Memory workers participate here.
@main enum Preservation {
    struct Note: Decodable {
        let kind: String
        let text: String
    }

    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("lab-preserve-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        var records: [(UUID, String, String)] = []
        var voice = 0
        do {
            let store = try JournalStore(root: root)
            for file in CommandLine.arguments.dropFirst() {
                let data = try Data(contentsOf: URL(fileURLWithPath: file))
                for note in try JSONDecoder().decode([Note].self, from: data) {
                    let id = UUID()
                    if note.kind.hasSuffix("Voice") {
                        voice += 1
                        let staged = root.appendingPathComponent("Staging/\(id).wav")
                        try Data("synthetic".utf8).write(to: staged)
                        try store.saveAudio(id: id, staged: staged, transcribe: true, capture: store.memoryCapture(id: id))
                        let claimed = try store.claim()!
                        try store.complete(claimed, text: note.text)
                    } else {
                        try store.saveText(id: id, text: note.text)
                    }
                    let pending = try store.nextAnalysis()!
                    guard try store.processAnalysis(pending), try !store.processAnalysis(pending),
                          let entry = try store.entry(id: id), entry.original.utf8.elementsEqual(note.text.utf8)
                    else { fatalError("initial preservation") }
                    let amended = note.text + "\n\nMy own revision."
                    try store.update(id: id, text: amended)
                    records.append((id, note.text, amended))
                    guard try store.processAnalysis(store.nextAnalysis()!) else { fatalError("revision") }
                }
            }
            try store.clearAudio()
            try store.execute("INSERT INTO entry_search(entry_search) VALUES('rebuild')")
        }
        let store = try JournalStore(root: root)
        guard try store.nextAnalysis() == nil else { fatalError("replay") }
        for (id, original, amended) in records {
            guard let entry = try store.entry(id: id),
                  entry.original.utf8.elementsEqual(original.utf8),
                  entry.reading.utf8.elementsEqual(amended.utf8) else { fatalError("manual correction lost") }
        }
        print("PASS byte-exact originals and manual readings after replay, expiry, FTS rebuild and reopen",
              records.count, "including scripted transcripts", voice)
    }
}
