import Foundation

/// Minimal Supabase Auth + PostgREST client over URLSession. Deliberately no
/// SDK dependency yet: the surface Sprint 1 needs is small, and request
/// building stays unit-testable without network or credentials.
struct SupabaseRESTClient {
    let config: SupabaseConfig
    var transport: (URLRequest) async throws -> (Data, URLResponse) = {
        try await URLSession.shared.data(for: $0)
    }

    func request(path: String, method: String, session: AuthSession?, body: Data? = nil) -> URLRequest {
        var request = URLRequest(url: config.url.appendingPathComponent(path))
        request.httpMethod = method
        request.setValue(config.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(session?.accessToken ?? config.anonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport(request)
        } catch {
            throw BackendError.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw BackendError.transport("Unexpected response from server.")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(ServerErrorBody.self, from: data))?.displayMessage
                ?? "Request failed (\(http.statusCode))."
            throw BackendError.fromServerMessage(message)
        }
        return data
    }

    private struct ServerErrorBody: Decodable {
        let message: String?
        let errorDescription: String?
        enum CodingKeys: String, CodingKey {
            case message
            case errorDescription = "error_description"
        }
        var displayMessage: String { message ?? errorDescription ?? "Request failed." }
    }

    // MARK: Auth

    private struct TokenResponse: Decodable {
        let accessToken: String
        let refreshToken: String
        let expiresIn: TimeInterval
        let user: User
        struct User: Decodable { let id: UUID; let email: String? }
        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case user
        }
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> AuthSession {
        let body = try JSONSerialization.data(withJSONObject: [
            "provider": "apple", "id_token": idToken, "nonce": nonce
        ])
        var request = request(path: "auth/v1/token", method: "POST", session: nil, body: body)
        request.url = URL(string: "\(config.url.absoluteString)/auth/v1/token?grant_type=id_token")
        let data = try await send(request)
        let token = try JSONDecoder().decode(TokenResponse.self, from: data)
        return AuthSession(
            userID: token.user.id, email: token.user.email,
            accessToken: token.accessToken, refreshToken: token.refreshToken,
            expiresAt: Date().addingTimeInterval(token.expiresIn))
    }

    // MARK: RPCs

    private func rpc<T: Decodable>(_ name: String, session: AuthSession, params: [String: Any]) async throws -> T {
        let body = try JSONSerialization.data(withJSONObject: params)
        let data = try await send(request(path: "rest/v1/rpc/\(name)", method: "POST", session: session, body: body))
        return try JSONDecoder().decode(T.self, from: data)
    }

    func createCouple(session: AuthSession, anniversary: Date?) async throws -> UUID {
        var params: [String: Any] = [:]
        if let anniversary {
            params["anniversary"] = ISO8601DateFormatter().string(from: anniversary)
        }
        return try await rpc("create_couple", session: session, params: params)
    }

    func createInvite(session: AuthSession, coupleID: UUID) async throws -> String {
        try await rpc("create_invite", session: session, params: ["target_couple": coupleID.uuidString])
    }

    func redeemInvite(session: AuthSession, code: String) async throws -> UUID {
        guard PairingCode.isValid(code) else { throw BackendError.invalidInviteCode }
        return try await rpc("redeem_invite", session: session,
                             params: ["raw_code": PairingCode.normalize(code)])
    }

    func myCoupleID(session: AuthSession) async throws -> UUID? {
        let data = try await send(request(path: "rest/v1/rpc/my_couple_id", method: "POST",
                                          session: session, body: Data("{}".utf8)))
        if String(decoding: data, as: UTF8.self) == "null" { return nil }
        return try JSONDecoder().decode(UUID.self, from: data)
    }

    // MARK: Profile

    func fetchProfile(session: AuthSession) async throws -> RemoteProfile? {
        var request = request(path: "rest/v1/profiles", method: "GET", session: session)
        request.url = URL(string: "\(config.url.absoluteString)/rest/v1/profiles?id=eq.\(session.userID.uuidString)&select=*")
        let data = try await send(request)
        return try JSONDecoder().decode([RemoteProfile].self, from: data).first
    }

    func upsertProfile(session: AuthSession, displayName: String, timezone: String) async throws {
        let body = try JSONSerialization.data(withJSONObject: [
            "id": session.userID.uuidString,
            "display_name": String(displayName.prefix(200)),
            "timezone": timezone
        ])
        var request = request(path: "rest/v1/profiles", method: "POST", session: session, body: body)
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        _ = try await send(request)
    }

    /// Generic upsert used by the sync engine outbox.
    func upsert(session: AuthSession, table: String, payload: Data) async throws {
        var request = request(path: "rest/v1/\(table)", method: "POST", session: session, body: payload)
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        _ = try await send(request)
    }
}

final class SupabaseAuthService: AuthService {
    private let client: SupabaseRESTClient
    private let store: SessionStore
    private(set) var currentSession: AuthSession?

    init(config: SupabaseConfig, store: SessionStore = KeychainSessionStore()) {
        self.client = SupabaseRESTClient(config: config)
        self.store = store
        self.currentSession = store.load()
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> AuthSession {
        let session = try await client.signInWithApple(idToken: idToken, nonce: nonce)
        currentSession = session
        store.save(session)
        return session
    }

    func signOut() async {
        currentSession = nil
        store.save(nil)
    }
}
