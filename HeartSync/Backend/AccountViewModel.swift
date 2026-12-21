import Foundation

@MainActor
final class AccountViewModel: ObservableObject {
    enum State: Equatable {
        case unconfigured
        case signedOut
        case signedIn(userID: UUID, coupleID: UUID?)
    }

    @Published private(set) var state: State
    @Published private(set) var profile: RemoteProfile?
    @Published var errorMessage: String?
    @Published private(set) var inviteCode: String?
    @Published private(set) var isBusy = false
    @Published var aiConsent = AIConsentState()

    private let config: SupabaseConfig?
    private let auth: AuthService
    private var client: SupabaseRESTClient? { config.map { SupabaseRESTClient(config: $0) } }

    init(config: SupabaseConfig? = SupabaseConfig.fromBundle()) {
        self.config = config
        if let config {
            let service = SupabaseAuthService(config: config)
            self.auth = service
            if let session = service.currentSession, !session.isExpired {
                self.state = .signedIn(userID: session.userID, coupleID: nil)
            } else {
                self.state = .signedOut
            }
        } else {
            self.auth = UnconfiguredAuthService()
            self.state = .unconfigured
        }
    }

    var isConfigured: Bool { config != nil }

    func signIn(credential: AppleCredential) async {
        await run {
            let session = try await auth.signInWithApple(
                idToken: credential.identityToken, nonce: credential.nonce)
            state = .signedIn(userID: session.userID, coupleID: nil)
            if let name = credential.fullName, let client {
                try? await client.upsertProfile(session: session, displayName: name,
                                                timezone: TimeZone.current.identifier)
            }
            await refresh()
        }
    }

    func signOut() async {
        await auth.signOut()
        profile = nil
        inviteCode = nil
        state = isConfigured ? .signedOut : .unconfigured
    }

    func refresh() async {
        guard let client, let session = auth.currentSession else { return }
        profile = try? await client.fetchProfile(session: session)
        let coupleID = try? await client.myCoupleID(session: session)
        state = .signedIn(userID: session.userID, coupleID: coupleID ?? nil)
    }

    func saveProfile(displayName: String) async {
        guard let client, let session = auth.currentSession else {
            errorMessage = BackendError.notAuthenticated.errorDescription
            return
        }
        await run {
            try await client.upsertProfile(session: session, displayName: displayName,
                                          timezone: TimeZone.current.identifier)
            await refresh()
        }
    }

    /// Create the couple (if needed) and mint a fresh invite code to share.
    func createInvite() async {
        guard let client, let session = auth.currentSession else {
            errorMessage = BackendError.notAuthenticated.errorDescription
            return
        }
        await run {
            var coupleID = try await client.myCoupleID(session: session)
            if coupleID == nil {
                coupleID = try await client.createCouple(session: session, anniversary: nil)
            }
            inviteCode = try await client.createInvite(session: session, coupleID: coupleID!)
            state = .signedIn(userID: session.userID, coupleID: coupleID)
        }
    }

    func joinCouple(code: String) async {
        guard PairingCode.isValid(code) else {
            errorMessage = BackendError.invalidInviteCode.errorDescription
            return
        }
        guard let client, let session = auth.currentSession else {
            errorMessage = BackendError.notAuthenticated.errorDescription
            return
        }
        await run {
            let coupleID = try await client.redeemInvite(session: session, code: code)
            state = .signedIn(userID: session.userID, coupleID: coupleID)
        }
    }

    private func run(_ operation: () async throws -> Void) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            try await operation()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}
