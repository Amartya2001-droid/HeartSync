import Foundation
import Security

protocol SessionStore {
    func load() -> AuthSession?
    func save(_ session: AuthSession?)
}

/// Keychain-backed session storage; tokens never touch UserDefaults.
struct KeychainSessionStore: SessionStore {
    private let service = "com.amartyakarmakar.heartsync.session"
    private let account = "supabase"

    func load() -> AuthSession? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return try? JSONDecoder().decode(AuthSession.self, from: data)
    }

    func save(_ session: AuthSession?) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard let session, let data = try? JSONEncoder().encode(session) else { return }
        var attributes = query
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }
}

protocol AuthService {
    var currentSession: AuthSession? { get }
    func signInWithApple(idToken: String, nonce: String) async throws -> AuthSession
    func signOut() async
}

/// Used until Amartya creates the Supabase project: every call fails with a
/// clear, honest error and the app remains local-first.
struct UnconfiguredAuthService: AuthService {
    var currentSession: AuthSession? { nil }
    func signInWithApple(idToken: String, nonce: String) async throws -> AuthSession {
        throw BackendError.notConfigured
    }
    func signOut() async {}
}
