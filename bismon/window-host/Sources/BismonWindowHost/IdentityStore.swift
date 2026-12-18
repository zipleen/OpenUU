import COpenUUCore
import Foundation
import Security

/// Keeps the identity of the Rust core (identity.json: certificate, private keys, trusted devices) in the login
/// Keychain, never in a file (AGENTS.md). Needs Native/WindowHost/patches/0005-identity-store.patch. The core calls the
/// two functions below on any of its threads; the Keychain functions are thread safe.
enum IdentityStore {
    private static let service = AppIdentity.bundleID
    private static let account = "core-identity"

    /// Call it once, before the first `OpenUUBridge`. Also removes an identity file of an older build.
    static func install() -> Bool {
        for name in ["identity.json", "identity.json.corrupt"] {
            try? Foundation.FileManager.default.removeItem(at: AppPaths.core.appendingPathComponent(name))
        }
        return openuu_set_identity_store(load, save, nil) == 0
    }

    private static var item: [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    /// -1: no identity yet. -2: the Keychain refused (the core then stops, it makes no new identity).
    nonisolated(unsafe) private static let load: OpenUUIdentityLoadCallback = { _, buffer, capacity in
        var query = IdentityStore.item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data else { return -2 }
            if data.count <= capacity, let buffer {
                data.copyBytes(to: buffer, count: data.count)
            }
            return data.count
        case errSecItemNotFound:
            return -1
        default:
            return -2
        }
    }

    nonisolated(unsafe) private static let save: OpenUUIdentitySaveCallback = { _, bytes, length in
        guard let bytes else { return -1 }
        let data = Data(bytes: bytes, count: length)
        let update: [CFString: Any] = [kSecValueData: data]
        switch SecItemUpdate(IdentityStore.item as CFDictionary, update as CFDictionary) {
        case errSecSuccess:
            return 0
        case errSecItemNotFound:
            var attributes = IdentityStore.item
            attributes[kSecValueData] = data
            attributes[kSecAttrLabel] = "\(AppIdentity.name) identity"
            // Not in iCloud Keychain and not in a backup to another Mac.
            attributes[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess ? 0 : -1
        default:
            return -1
        }
    }
}
