import Foundation
import Security
import CryptoKit
import IOKit

/// Outcome reported when explicitly saving or clearing an API key.
public enum APIKeySaveOutcome: Sendable, Equatable {
    case savedLocalAndKeychain
    case savedLocalOnly(keychainStatus: OSStatus?)
    case cleared
}

/// Zero-prompt-on-launch local API key store:
/// - **Reads (`loadAPIKey`)** NEVER touch macOS Keychain (`SecItemCopyMatching`), eliminating
///   unexpected macOS Keychain authorization dialogs at app startup or across local ad-hoc rebuilds.
///   Instead, reads come strictly from MO's owner-only (`0600`) AES-256-GCM encrypted local vault
///   bound to this Mac's hardware UUID (`~/Library/Application Support/MO/.api_keys.vault`).
/// - **Explicit Save (`saveAPIKey(..., syncToKeychain: true)`)** is triggered ONLY when the user
///   deliberately clicks "保存密钥 / Save Key", saving to the encrypted local vault and syncing
///   to macOS Keychain on demand.
/// - **Silent Persist (`syncToKeychain: false`)** persists verified keys exclusively in the
///   encrypted local vault without touching macOS Keychain.
public enum KeychainStore {
    private static let service = "com.mo.macvitals.apikeys"
    private static let vaultLock = NSLock()

    private static var appSupportMODir: URL {
        let appSup = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return appSup.appendingPathComponent("MO", isDirectory: true)
    }

    private static var encryptedVaultURL: URL {
        appSupportMODir.appendingPathComponent(".api_keys.vault")
    }

    private static var legacyPlainVaultURL: URL {
        appSupportMODir.appendingPathComponent(".api_keys.json")
    }

    /// Saves an API key to MO's AES-256-GCM encrypted local vault (`0600`).
    /// Pass `syncToKeychain: true` ONLY when triggered by the user explicitly clicking "保存密钥 / Save Key".
    @discardableResult
    public static func saveAPIKey(
        _ key: String,
        for provider: LLMProviderType,
        syncToKeychain: Bool = false
    ) -> APIKeySaveOutcome {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let account = provider.rawValue

        // 1. Always update encrypted owner-only local vault (never triggers macOS Keychain prompts)
        vaultLock.lock()
        var dict = loadLocalVaultDictLocked()
        if trimmed.isEmpty {
            dict.removeValue(forKey: account)
        } else {
            dict[account] = trimmed
        }
        saveLocalVaultDictLocked(dict)
        vaultLock.unlock()

        // 2. Only interact with macOS Keychain on explicit user Save / Clear actions
        guard syncToKeychain else {
            return trimmed.isEmpty ? .cleared : .savedLocalOnly(keychainStatus: nil)
        }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        if trimmed.isEmpty {
            return .cleared
        }

        var attrs = query
        attrs[kSecAttrLabel as String] = "MO API Key (\(provider.rawValue))"
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        attrs[kSecValueData as String] = Data(trimmed.utf8)

        let status = SecItemAdd(attrs as CFDictionary, nil)
        if status == errSecSuccess {
            return .savedLocalAndKeychain
        }
        return .savedLocalOnly(keychainStatus: status)
    }

    /// Loads an API key strictly from MO's encrypted local vault (never invokes `SecItemCopyMatching`,
    /// guaranteeing zero macOS Keychain authorization popups on app launch or tab navigation).
    public static func loadAPIKey(for provider: LLMProviderType) -> String {
        vaultLock.lock()
        defer { vaultLock.unlock() }
        return loadLocalVaultDictLocked()[provider.rawValue] ?? ""
    }

    /// Explicitly removes a provider's API key from local vault and optionally macOS Keychain.
    public static func clearAPIKey(for provider: LLMProviderType, clearKeychain: Bool = true) {
        _ = saveAPIKey("", for: provider, syncToKeychain: clearKeychain)
    }

    // MARK: - Encrypted Local Vault (AES-256-GCM + Hardware UUID + POSIX 0600)

    private static func machineHardwareUUID() -> String {
        let expert = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPlatformExpertDevice"))
        guard expert != 0 else {
            return "\(NSUserName()):\(NSHomeDirectory())"
        }
        defer { IOObjectRelease(expert) }
        if let uuid = IORegistryEntryCreateCFProperty(
            expert,
            kIOPlatformUUIDKey as CFString,
            kCFAllocatorDefault,
            0
        )?.takeRetainedValue() as? String, !uuid.isEmpty {
            return uuid
        }
        return "\(NSUserName()):\(NSHomeDirectory())"
    }

    private static func vaultSymmetricKey() -> SymmetricKey {
        let material = "\(service)|\(machineHardwareUUID())|mo-local-vault-v1"
        let digest = SHA256.hash(data: Data(material.utf8))
        return SymmetricKey(data: digest)
    }

    private static func loadLocalVaultDictLocked() -> [String: String] {
        // 1. Primary: AES-256-GCM encrypted vault
        if let encrypted = try? Data(contentsOf: encryptedVaultURL),
           let box = try? AES.GCM.SealedBox(combined: encrypted),
           let decrypted = try? AES.GCM.open(box, using: vaultSymmetricKey()),
           let dict = try? JSONDecoder().decode([String: String].self, from: decrypted) {
            return dict
        }

        // 2. Seamless one-time migration from legacy plaintext `.api_keys.json` -> encrypted `.api_keys.vault`
        if let legacyData = try? Data(contentsOf: legacyPlainVaultURL),
           let legacyDict = try? JSONDecoder().decode([String: String].self, from: legacyData) {
            if !legacyDict.isEmpty {
                saveLocalVaultDictLocked(legacyDict)
            }
            try? FileManager.default.removeItem(at: legacyPlainVaultURL)
            return legacyDict
        }

        return [:]
    }

    private static func saveLocalVaultDictLocked(_ dict: [String: String]) {
        let fm = FileManager.default
        let dir = appSupportMODir
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        // Always remove legacy plaintext mirror once migrated/updated
        if fm.fileExists(atPath: legacyPlainVaultURL.path) {
            try? fm.removeItem(at: legacyPlainVaultURL)
        }

        if dict.isEmpty {
            try? fm.removeItem(at: encryptedVaultURL)
            return
        }

        guard let plaintext = try? JSONEncoder().encode(dict),
              let sealed = try? AES.GCM.seal(plaintext, using: vaultSymmetricKey()),
              let combined = sealed.combined else {
            return
        }

        try? combined.write(to: encryptedVaultURL, options: [.atomic])
        try? fm.setAttributes([.posixPermissions: NSNumber(value: Int16(0o600))], ofItemAtPath: encryptedVaultURL.path)
    }
}
