import Foundation

enum LocalSpeech {
    private static let queue = DispatchQueue(label: "Hushmind.local-speech", qos: .utility)
    static let sandboxProfile = "(version 1)(allow default)(deny network*)"

    static func transcribe(audio: URL, model: URL) async throws -> String {
        let job = WhisperProcess()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    continuation.resume(with: Result {
                        try job.transcribe(audio: audio, model: model)
                    })
                }
            }
        } onCancel: {
            job.cancel()
        }
    }
}

private final class WhisperProcess: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false

    func transcribe(audio: URL, model: URL) throws -> String {
        try checkCancellation()
        guard readableFile(model) else { throw LocalSpeechError.modelUnavailable }
        guard readableFile(audio) else { throw LocalSpeechError.audioUnavailable }

        let sandbox = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        guard let helper = Bundle.main.executableURL?.deletingLastPathComponent()
            .appendingPathComponent("whisper-cli"),
            FileManager.default.isExecutableFile(atPath: helper.path),
            FileManager.default.isExecutableFile(atPath: sandbox.path) else {
            throw LocalSpeechError.engineUnavailable
        }

        let output = Pipe()
        let child = Process()
        let workingDirectory = audio.deletingLastPathComponent()
        child.executableURL = sandbox
        child.currentDirectoryURL = workingDirectory
        child.environment = ["PATH": "/usr/bin:/bin", "TMPDIR": workingDirectory.path]
        child.arguments = [
            "-p", LocalSpeech.sandboxProfile, helper.path,
            "-m", model.path, "-f", audio.path, "-l", "auto", "-t", "4",
            "-np", "-otxt", "-of", "-"
        ]
        child.standardInput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        child.standardOutput = output

        try launch(child)
        defer { lock.withLock { process = nil } }

        // Drain concurrently with inference, including output larger than the pipe buffer.
        let transcript = output.fileHandleForReading.readDataToEndOfFile()
        child.waitUntilExit()
        try checkCancellation()
        guard child.terminationReason == .exit, child.terminationStatus == 0,
              let raw = String(data: transcript, encoding: .utf8) else {
            throw LocalSpeechError.transcriptionFailed
        }
        let text = romanizeHindi(raw.trimmingCharacters(in: .whitespacesAndNewlines))
        guard !text.isEmpty else { throw LocalSpeechError.noSpeech }
        return text
    }

    func cancel() {
        lock.withLock {
            cancelled = true
            if let process, process.isRunning { process.terminate() }
        }
    }

    private func checkCancellation() throws {
        if lock.withLock({ cancelled }) { throw CancellationError() }
    }

    private func launch(_ child: Process) throws {
        try lock.withLock {
            guard !cancelled else { throw CancellationError() }
            do {
                try child.run()
                process = child
            } catch {
                throw LocalSpeechError.engineUnavailable
            }
        }
    }

    private func readableFile(_ url: URL) -> Bool {
        guard url.isFileURL,
              let attributes = try? url.resourceValues(forKeys: [.isRegularFileKey, .isReadableKey]) else {
            return false
        }
        return attributes.isRegularFile == true && attributes.isReadable == true
    }

    private func romanizeHindi(_ text: String) -> String {
        let devanagari = text.replacing(/\p{Devanagari}+/) { match in
            let word = String(match.output)
            let transform = StringTransform("Devanagari-Latin; NFD; [:Nonspacing Mark:] Remove; NFC")
            guard let latin = word.applyingTransform(transform, reverse: false) else { return word }
            // ICU retains an inherent a on some final consonants in Hindi.
            if let last = word.unicodeScalars.last,
               (0x0915...0x0939).contains(last.value), latin.hasSuffix("a") {
                return String(latin.dropLast())
            }
            return latin
        }
        // Whisper sometimes writes Hindi in the Urdu script even when it detects Hindi.
        // Unwritten Urdu vowels can't always be recovered by transliteration.
        return devanagari.replacing(/\p{Arabic}+/) { match in
            let word = String(match.output)
            guard let latin = word.applyingTransform(.toLatin, reverse: false),
                  let plain = latin.applyingTransform(.stripDiacritics, reverse: false) else { return word }
            return plain.replacingOccurrences(of: "ʱ", with: "h")
        }
    }
}

private enum LocalSpeechError: LocalizedError {
    case engineUnavailable, modelUnavailable, audioUnavailable, transcriptionFailed, noSpeech

    var errorDescription: String? {
        switch self {
        case .engineUnavailable: "The offline speech engine couldn’t start."
        case .modelUnavailable: "Choose a readable Whisper GGML model in Settings."
        case .audioUnavailable: "The recording couldn’t be opened."
        case .transcriptionFailed: "Local transcription failed. The recording is available to retry."
        case .noSpeech: "No speech was recognised. The recording is available to retry."
        }
    }
}
