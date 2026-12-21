import Foundation

/// Backend configuration. No real project exists yet: values come from
/// Info.plist keys fed by build settings, and placeholders mean the app
/// stays fully local-first with accounts disabled.
struct SupabaseConfig: Equatable {
    let url: URL
    let anonKey: String

    var isConfigured: Bool {
        url.scheme == "https"
            && !(url.host ?? "").contains("YOUR_PROJECT")
            && !anonKey.isEmpty
            && !anonKey.contains("YOUR_")
            && !anonKey.hasPrefix("$(")
    }

    static func fromBundle(_ bundle: Bundle = .main) -> SupabaseConfig? {
        guard let rawURL = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
              let key = bundle.object(forInfoDictionaryKey: "SUPABASE_ANON_KEY") as? String,
              let url = URL(string: rawURL) else { return nil }
        let config = SupabaseConfig(url: url, anonKey: key)
        return config.isConfigured ? config : nil
    }
}

enum BackendError: Error, Equatable, LocalizedError {
    case notConfigured
    case notAuthenticated
    case invalidInviteCode
    case alreadyPaired
    case rateLimited
    case server(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Accounts are not set up yet. HeartSync keeps working on this device."
        case .notAuthenticated:
            return "Sign in first, then try again."
        case .invalidInviteCode:
            return "That invite code is not valid or has expired. Ask your partner for a fresh one."
        case .alreadyPaired:
            return "You are already paired. Leave the current couple before joining another."
        case .rateLimited:
            return "Too many attempts. Wait a while before trying another code."
        case .server(let message), .transport(let message):
            return message
        }
    }

    /// Maps PostgREST/RPC exception messages from the pairing migrations.
    static func fromServerMessage(_ message: String) -> BackendError {
        if message.contains("invalid_code") || message.contains("own_invite") { return .invalidInviteCode }
        if message.contains("already_paired") || message.contains("couple_full") { return .alreadyPaired }
        if message.contains("rate_limited") { return .rateLimited }
        if message.contains("not_authenticated") { return .notAuthenticated }
        return .server(message)
    }
}
