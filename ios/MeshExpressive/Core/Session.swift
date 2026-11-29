import Foundation
import Security

/// Хранилище сессии. Секреты лежат в Keychain (аналог EncryptedSharedPreferences в Android-версии),
/// обычные настройки и кэш — в UserDefaults.
final class Session {
    static let shared = Session()

    // MARK: Keychain-backed secrets
    @Keychained("authToken") var authToken: String?
    @Keychained("meshRefreshToken") var meshRefreshToken: String?
    @Keychained("mosAccessToken") var mosAccessToken: String?
    @Keychained("mosRefreshToken") var mosRefreshToken: String?
    @Keychained("oauthClientId") var oauthClientId: String?
    @Keychained("oauthClientSecret") var oauthClientSecret: String?
    @Keychained("oauthCodeVerifier") var oauthCodeVerifier: String?

    // MARK: Plain settings
    private let d = UserDefaults.standard
    var profileId: String {
        get { d.string(forKey: "profileId") ?? "" }
        set { d.set(newValue, forKey: "profileId") }
    }
    var oauthClientRegisteredAt: Double {
        get { d.double(forKey: "oauthClientRegisteredAt") }
        set { d.set(newValue, forKey: "oauthClientRegisteredAt") }
    }
    var isLoggedIn: Bool { !(authToken ?? "").isEmpty }

    func cache<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { d.set(data, forKey: "cache.\(key)") }
    }
    func cached<T: Decodable>(_ type: T.Type, key: String) -> T? {
        guard let data = d.data(forKey: "cache.\(key)") else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    func logout() {
        authToken = nil; meshRefreshToken = nil; mosAccessToken = nil; mosRefreshToken = nil
        oauthCodeVerifier = nil
        profileId = ""
        for key in d.dictionaryRepresentation().keys where key.hasPrefix("cache.") { d.removeObject(forKey: key) }
    }
}

@propertyWrapper
struct Keychained {
    let key: String
    init(_ key: String) { self.key = key }

    private var base: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "ru.mesh.expressive.ios",
         kSecAttrAccount as String: key]
    }

    var wrappedValue: String? {
        get {
            var q = base
            q[kSecReturnData as String] = true
            q[kSecMatchLimit as String] = kSecMatchLimitOne
            var out: AnyObject?
            guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        nonmutating set {
            SecItemDelete(base as CFDictionary)
            guard let newValue, !newValue.isEmpty else { return }
            var q = base
            q[kSecValueData as String] = Data(newValue.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
    }
}
