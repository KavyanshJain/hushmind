import Foundation

/// The experiment has no production vault path or preference domain.
enum LabIdentity {
    static let displayName = "Hushmind Lab"
    static let bundleID = "app.hushmind.lab"
    static let qaBundleID = "app.hushmind.lab.qa"

    static var hasExpectedBundle: Bool {
        #if HUSHMIND_QA
        Bundle.main.bundleIdentifier == qaBundleID
        #else
        Bundle.main.bundleIdentifier == bundleID
        #endif
    }

    static func vaultFolder() throws -> URL {
        guard hasExpectedBundle else { throw VaultError.isolation }
        #if HUSHMIND_QA
        guard let path = ProcessInfo.processInfo.environment["HUSHMIND_QA_DIR"] else {
            throw VaultError.isolation
        }
        let build = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().resolvingSymlinksInPath()
        let scratch = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL.resolvingSymlinksInPath()
        guard build.lastPathComponent == ".build", scratch.path.hasPrefix(build.path + "/"),
              let suite = scratch.path.dropFirst(build.path.count + 1).split(separator: "/").first,
              suite.hasPrefix("acceptance.") else { throw VaultError.isolation }
        return try isolatedChild("Vault", of: scratch)
        #else
        let support = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                   appropriateFor: nil, create: true)
        return try isolatedChild(bundleID, of: support.resolvingSymlinksInPath())
        #endif
    }

    private static func isolatedChild(_ name: String, of parent: URL) throws -> URL {
        let path = parent.appendingPathComponent(name, isDirectory: true)
        guard path.resolvingSymlinksInPath().path == path.path else { throw VaultError.isolation }
        return path
    }
}
