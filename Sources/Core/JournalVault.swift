import Darwin
import Foundation
import Security

enum VaultError: LocalizedError {
    case locked, busy, setup, mount, missingKey, isolation
    var errorDescription: String? {
        switch self {
        case .isolation: return "Hushmind Lab needs its own application identity and journal folder."
        case .locked: return "Unlock the login keychain and allow Hushmind to open your journal, then try again."
        case .busy: return "This journal is already open in another Hushmind process."
        case .setup: return "The encrypted journal could not be created. Check free space and try again."
        case .mount: return "The encrypted journal could not be opened. Check available disk space and try again."
        case .missingKey: return "This vault’s key is missing from the login keychain. Restore the matching keychain to reopen it."
        }
    }
}

/// Both the SQLite connection and the recorder live inside the same AES-256 volume.
final class JournalVault: @unchecked Sendable {
    let root: URL
    private let container: URL
    private let lockFD: Int32
    private let files = FileManager.default
    private var attached = false

    init(container: URL) throws {
        self.container = container
        root = container.appendingPathComponent("Open", isDirectory: true)
        try files.createDirectory(at: container, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let fd = Darwin.open(container.appendingPathComponent("Session.lock").path, O_RDWR | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw VaultError.setup }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { Darwin.close(fd); throw VaultError.busy }
        lockFD = fd
    }

    deinit { Darwin.close(lockFD) }

    func unlock() throws {
        let image = container.appendingPathComponent("Journal.sparsebundle")
        guard root.resolvingSymlinksInPath().path == root.path,
              image.resolvingSymlinksInPath().path == image.path else { throw VaultError.isolation }
        let exists = files.fileExists(atPath: image.path)
        let key = try loadKey(existing: exists)
        if !exists {
            let new = container.appendingPathComponent("Creating-\(UUID().uuidString).sparsebundle")
            do {
                _ = try disk(["create", "-size", "64g", "-type", "SPARSEBUNDLE", "-fs", "APFS", "-volname",
                              LabIdentity.displayName, "-nospotlight", "-encryption", "AES-256", "-stdinpass", new.path], key: key)
                try files.moveItem(at: new, to: image)
            } catch {
                try? files.removeItem(at: new)
                throw VaultError.setup
            }
        }
        if files.fileExists(atPath: root.path) {
            let existingRoot = URL(fileURLWithPath: root.path)
            if try existingRoot.resourceValues(forKeys: [.isVolumeKey]).isVolume == true {
                try recoverMount(of: image)
            }
        }
        if !attached {
            try files.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard try files.contentsOfDirectory(atPath: root.path).isEmpty else { throw VaultError.mount }
            _ = try disk(["attach", "-nobrowse", "-noautoopen", "-owners", "on", "-mountpoint", root.path, "-stdinpass", image.path], key: key)
            attached = true
        }
        // Protect against a rejected attach or an independently detached volume.
        let mounted = try root.resourceValues(forKeys: [.isVolumeKey])
        guard mounted.isVolume == true else { throw VaultError.mount }
        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: root.path)
        let marker = root.appendingPathComponent(".metadata_never_index")
        if !files.fileExists(atPath: marker.path) { try Data().write(to: marker) }
        var mountedRoot = root
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try mountedRoot.setResourceValues(flags)
    }

    /// Validate the backing image when recovering a mount left behind by an interrupted app.
    private func recoverMount(of image: URL) throws {
        let info = try disk(["info", "-plist"])
        let plist = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        let images = plist?["images"] as? [[String: Any]] ?? []
        func canonical(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().path }
        for item in images {
            let entities = item["system-entities"] as? [[String: Any]] ?? []
            for entity in entities {
                guard let path = entity["mount-point"] as? String, canonical(path) == canonical(root.path) else { continue }
                guard let backing = item["image-path"] as? String, canonical(backing) == canonical(image.path) else { throw VaultError.mount }
                attached = true
            }
        }
        guard attached else { throw VaultError.mount }
    }

    func seal() throws {
        guard attached else { return }
        _ = try disk(["detach", root.path])
        attached = false
    }

    private func loadKey(existing: Bool) throws -> Data {
        guard LabIdentity.hasExpectedBundle, var service = Bundle.main.bundleIdentifier else {
            throw VaultError.isolation
        }
        #if HUSHMIND_QA
        let suite = container.deletingLastPathComponent()
        let name = suite.lastPathComponent == "pictures"
            ? suite.deletingLastPathComponent().lastPathComponent + ".pictures"
            : suite.lastPathComponent
        service += "." + name
        #endif
        let lookup: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service + ".vault",
            kSecAttrAccount as String: "local-volume-key"
        ]
        var query = lookup
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        #if HUSHMIND_QA && KEYCHAIN_PROBE
        print("QA key lookup status", status)
        #endif
        if status == errSecSuccess, let data = result as? Data { return data }
        guard status == errSecItemNotFound else { throw VaultError.locked }
        guard !existing else { throw VaultError.missingKey }
        var secret = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, secret.count, &secret) == errSecSuccess else { throw VaultError.setup }
        let key = Data(secret).base64EncodedData()
        var insert = lookup
        insert[kSecValueData as String] = key
        insert[kSecAttrLabel as String] = "\(LabIdentity.displayName) encrypted journal"
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw VaultError.locked }
        return key
    }

    private func disk(_ arguments: [String], key: Data? = nil) throws -> Data {
        let proc = Process(), input = Pipe(), output = Pipe()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        proc.arguments = arguments
        proc.standardInput = input
        proc.standardOutput = output
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        // hdiutil reads its secret to EOF. No keys in arguments, environment, or diagnostics.
        if let key { try input.fileHandleForWriting.write(contentsOf: key) }
        try input.fileHandleForWriting.close()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { throw VaultError.mount }
        return data
    }
}
