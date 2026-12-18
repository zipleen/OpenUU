import Foundation
import Security

/// The password of the host. It is only in the login Keychain and in memory, never in a setting, a file, a log or
/// the pasteboard (AGENTS.md). The panel shows it; the user types it on the other device.
enum PasswordStore {
    enum LoadResult {
        case found(String)
        case missing
        case failed
    }

    private static var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: AppIdentity.bundleID,
            kSecAttrAccount: "host-password",
        ]
    }

    static func load() -> LoadResult {
        var query = item
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data, let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                return .failed
            }
            return .found(text)
        case errSecItemNotFound:
            return .missing
        default:
            return .failed
        }
    }

    static func save(_ password: String) -> Bool {
        // Delete first: an item made by a build with another signature can refuse an update.
        SecItemDelete(item as CFDictionary)
        var attributes = item
        attributes[kSecAttrLabel] = AppIdentity.name
        attributes[kSecValueData] = Data(password.utf8)
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}
