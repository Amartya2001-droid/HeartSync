import AuthenticationServices
import CryptoKit
import Foundation

/// Sign in with Apple plumbing. Requires the Sign in with Apple capability
/// on the App ID (Amartya's Apple Developer step) before it can succeed on
/// device; the code path is complete and fails honestly until then.
enum AppleNonce {
    static func random(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in charset.randomElement(using: &generator)! })
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

struct AppleCredential {
    let identityToken: String
    let nonce: String
    let fullName: String?
    let email: String?
}

enum AppleSignInError: Error, LocalizedError {
    case missingIdentityToken
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingIdentityToken: return "Apple did not return an identity token. Try again."
        case .cancelled: return "Sign in was cancelled."
        }
    }
}

extension AppleCredential {
    init(authorization: ASAuthorization, nonce: String) throws {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = credential.identityToken,
              let token = String(data: tokenData, encoding: .utf8) else {
            throw AppleSignInError.missingIdentityToken
        }
        self.identityToken = token
        self.nonce = nonce
        self.fullName = credential.fullName.flatMap {
            PersonNameComponentsFormatter().string(from: $0)
        }.flatMap { $0.isEmpty ? nil : $0 }
        self.email = credential.email
    }
}
