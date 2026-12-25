import Foundation
import Security

/// Hands the latest readings from the app to the lock screen widgets.
///
/// Kept in the keychain, which the app and its widget extension can share without an App Group on the
/// developer account. The app writes to its own keychain group. The extension is allowed to read that
/// group by LiveActivity.entitlements. It holds one item of a few KB: the state the lock screen strip shows.
enum LockScreenWidgetStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "trio.lockScreenWidgets",
        kSecAttrAccount as String: "latestState"
    ]

    @discardableResult static func save(_ state: LiveActivityAttributes.ContentState) -> Bool {
        guard let data = try? JSONEncoder().encode(state) else { return false }
        // Readable while the phone is locked, once it has been unlocked after a restart. Never leaves this phone.
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        guard status == errSecItemNotFound else { return status == errSecSuccess }
        return SecItemAdd(query.merging(values) { _, new in new } as CFDictionary, nil) == errSecSuccess
    }

    static func load() -> LiveActivityAttributes.ContentState? {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess, let data = result as? Data
        else { return nil }
        return try? JSONDecoder().decode(LiveActivityAttributes.ContentState.self, from: data)
    }
}
