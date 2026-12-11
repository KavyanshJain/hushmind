import AVFoundation
import Darwin
import Foundation

@MainActor
final class MicrophoneCapture {
    private let authorize: @MainActor () async -> Bool
    private var pendingStart: UUID?
    private var recorder: AVAudioRecorder?
    private var destination: URL?

    convenience init() {
        self.init(authorize: {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: true
            case .notDetermined: await AVCaptureDevice.requestAccess(for: .audio)
            default: false
            }
        })
    }

    init(authorize: @escaping @MainActor () async -> Bool) {
        self.authorize = authorize
    }

    func start(to url: URL) async throws {
        guard pendingStart == nil, destination == nil else { throw MicrophoneError.busy }
        let request = UUID()
        pendingStart = request
        defer {
            if pendingStart == request { pendingStart = nil }
        }

        let allowed = await authorize()
        try Task.checkCancellation()
        guard pendingStart == request else { throw CancellationError() }
        guard allowed else { throw MicrophoneError.permissionDenied }

        // The caller supplies a path inside the mounted encrypted vault.
        guard url.isFileURL, url.pathExtension.lowercased() == "wav" else {
            throw MicrophoneError.cannotOpen
        }
        let fd = Darwin.open(url.path, O_CREAT | O_EXCL | O_WRONLY, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw MicrophoneError.cannotOpen }
        Darwin.close(fd)

        do {
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16,
                AVLinearPCMIsFloatKey: false,
                AVLinearPCMIsBigEndianKey: false
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            guard recorder.record() else { throw MicrophoneError.cannotStart }
            self.recorder = recorder
            destination = url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw MicrophoneError.cannotStart
        }
    }

    func pause() {
        recorder?.pause()
    }

    func resume() throws {
        guard let recorder, recorder.isRecording || recorder.record() else {
            throw MicrophoneError.cannotStart
        }
    }

    func finish() throws {
        guard let destination else { throw MicrophoneError.noRecording }
        recorder?.stop()
        recorder = nil

        // stop() finalizes the WAV header. Keep the file available for retry if syncing fails.
        guard let audio = try? AVAudioFile(forReading: destination), audio.length > 0 else {
            throw MicrophoneError.noRecording
        }
        do {
            let handle = try FileHandle(forWritingTo: destination)
            defer { try? handle.close() }
            try handle.synchronize()
            self.destination = nil
        } catch {
            throw MicrophoneError.cannotFinish
        }
    }

    func cancel() {
        pendingStart = nil
        recorder?.stop()
        recorder = nil
        if let destination {
            try? FileManager.default.removeItem(at: destination)
        }
        destination = nil
    }

    var level: Double {
        guard let recorder, recorder.isRecording else { return 0 }
        recorder.updateMeters()
        let decibels = Double(recorder.averagePower(forChannel: 0))
        return min(1, max(0, (decibels + 55) / 55))
    }
}

private enum MicrophoneError: LocalizedError {
    case busy, permissionDenied, cannotOpen, cannotStart, noRecording, cannotFinish

    var errorDescription: String? {
        switch self {
        case .busy: "A recording is already open."
        case .permissionDenied: "Microphone access is off. Allow Hushmind under System Settings → Privacy & Security → Microphone, or use Write."
        case .cannotOpen: "The audio file couldn’t be created."
        case .cannotStart: "The microphone couldn’t start. Check your input device and try again."
        case .noRecording: "No audio was captured."
        case .cannotFinish: "The recording couldn’t be saved. Try saving again."
        }
    }
}
