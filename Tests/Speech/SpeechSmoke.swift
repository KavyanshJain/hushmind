import AVFoundation
import Darwin
import Foundation

@main
struct SpeechSmoke {
    @MainActor
    static func main() async {
        let arguments = CommandLine.arguments
        if arguments.count == 3, arguments[1] == "--connect", let port = UInt16(arguments[2]) {
            exit(connectionResult(port: port))
        }

        guard arguments.count == 3 else {
            print("Expected model and fixture directory paths.")
            exit(2)
        }
        let model = URL(fileURLWithPath: arguments[1])
        let fixtures = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let network = await check("Network isolation") { try testNetworkSandbox() }
        let denial = await check("Microphone denial") { try await testMicrophoneDenial(in: fixtures) }
        let cancellation = await check("Cancellation") { try await testCancellation(in: fixtures, model: model) }
        let english = await check("English recognition") {
            let transcript = try await transcribe("english", in: fixtures, model: model)
            guard transcript.contains("Maya"), transcript.contains("goals for") else {
                throw Failure("Expected the name Maya and the goal plan.")
            }
        }
        let mixed = await check("Hinglish recognition, native Hindi voice") {
            let transcript = try await transcribe("mixed", in: fixtures, model: model)
            guard preservesCodeSwitch(transcript), transcript.localizedCaseInsensitiveContains("Maya") else {
                throw Failure("Expected the Hindi opening in readable Latin, the English task, and the name Maya.")
            }
        }
        let mixed2 = await check("Hinglish recognition, Indian English voice") {
            let transcript = try await transcribe("mixed2", in: fixtures, model: model)
            guard preservesCodeSwitch(transcript),
                  transcript.localizedCaseInsensitiveContains("search feature"),
                  transcript.localizedCaseInsensitiveContains("Maya"),
                  transcript.localizedCaseInsensitiveContains("Karan") else {
                throw Failure("Expected a readable Hindi opening and both names alongside the English search phrase.")
            }
        }

        exit(network && denial && cancellation && english && mixed && mixed2 ? 0 : 1)
    }

    @MainActor
    private static func check(_ name: String, _ run: @MainActor () async throws -> Void) async -> Bool {
        do {
            try await run()
            print("PASS \(name)")
            return true
        } catch {
            print("FAIL \(name) — \(error.localizedDescription)")
            return false
        }
    }

    private static func preservesCodeSwitch(_ transcript: String) -> Bool {
        let normalized = transcript.lowercased()
        return normalized.contains("din") && normalized.contains("tha")
            && normalized.contains("finished the back")
            && transcript.allSatisfy { $0.isASCII }
    }

    @MainActor
    private static func testMicrophoneDenial(in fixtures: URL) async throws {
        let denied = MicrophoneCapture(authorize: { false })
        let recording = fixtures.appendingPathComponent("denied.wav")
        do {
            try await denied.start(to: recording)
            throw Failure("Denied capture unexpectedly succeeded.")
        } catch {
            guard error.localizedDescription.contains("Microphone access is off"),
                  !FileManager.default.fileExists(atPath: recording.path) else { throw error }
        }
        print("Injected microphone denial left no recording file.")
    }

    private static func testCancellation(in fixtures: URL, model: URL) async throws {
        let longAudio = fixtures.appendingPathComponent("cancel.wav")
        let task = Task { try await LocalSpeech.transcribe(audio: longAudio, model: model) }
        try await Task.sleep(for: .milliseconds(400))
        let start = ContinuousClock.now
        task.cancel()
        do {
            _ = try await task.value
            throw Failure("Transcription unexpectedly completed instead of cancelling.")
        } catch is CancellationError {
            let elapsed = start.duration(to: .now)
            guard elapsed < .seconds(2) else { throw Failure("Speech cancellation took \(elapsed).") }
            print("Active speech process cancelled in \(elapsed).")
        }
    }

    private static func transcribe(_ name: String, in directory: URL, model: URL) async throws -> String {
        let url = directory.appendingPathComponent("\(name).wav")
        let file = try AVAudioFile(forReading: url)
        let duration = Double(file.length) / file.fileFormat.sampleRate
        let start = ContinuousClock.now
        let text = try await LocalSpeech.transcribe(audio: url, model: model)
        print("\(name) [\(String(format: "%.3f", duration)) s of audio, \(start.duration(to: .now)) inference]\n\(text)")
        return text
    }

    private static func testNetworkSandbox() throws {
        let server = socket(AF_INET, SOCK_STREAM, 0)
        guard server >= 0 else { throw Failure("Couldn’t open a fixture listener.") }
        defer { close(server) }
        var address = loopback(port: 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(server, $0, length) }
        }
        guard bound == 0, listen(server, 1) == 0 else { throw Failure("Couldn’t bind the fixture listener.") }
        let assigned = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(server, $0, &length) }
        }
        guard assigned == 0 else { throw Failure("Couldn’t resolve the fixture listener port.") }
        let port = UInt16(bigEndian: address.sin_port)
        guard connectionResult(port: port) == 0 else { throw Failure("Loopback connection failed before sandboxing.") }

        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
        guard let executable = Bundle.main.executableURL else { throw Failure("Couldn’t find the fixture executable.") }
        child.arguments = ["-p", LocalSpeech.sandboxProfile, executable.path, "--connect", String(port)]
        try child.run()
        child.waitUntilExit()
        guard child.terminationStatus == 2 else { throw Failure("Expected a policy denial from the network probe.") }
        print("Loopback connected outside the profile and was denied by the inference sandbox.")
    }

    private static func connectionResult(port: UInt16) -> Int32 {
        let client = socket(AF_INET, SOCK_STREAM, 0)
        guard client >= 0 else { return errno == EPERM || errno == EACCES ? 2 : 3 }
        defer { close(client) }
        var address = loopback(port: port)
        let status = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(client, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if status == 0 { return 0 }
        return errno == EPERM || errno == EACCES ? 2 : 3
    }

    private static func loopback(port: UInt16) -> sockaddr_in {
        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        return address
    }

    private struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
}
