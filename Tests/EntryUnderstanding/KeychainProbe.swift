import Foundation
import Security

@main enum KeychainProbe {
    static func main() throws {
        guard SecKeychainSetUserInteractionAllowed(false) == errSecSuccess else { throw VaultError.isolation }
        let vault = try JournalVault(container: LabIdentity.vaultFolder())
        #if BUILD_B
        print("Build B")
        #else
        print("Build A")
        #endif
        do {
            try vault.unlock()
            let marker = vault.root.appendingPathComponent("Fictional")
            let data = Data("fixture only".utf8)
            if CommandLine.arguments.last == "seed" { try data.write(to: marker) }
            guard try Data(contentsOf: marker) == data else { throw VaultError.mount }
            try vault.seal()
            print("Verified marker and sealed vault")
        } catch VaultError.locked {
            #if BUILD_B
            print("Different build could not read the QA key without interaction")
            #else
            throw VaultError.locked
            #endif
        }
    }
}
