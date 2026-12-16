import CommonCrypto
import CryptoKit
import Foundation

/// Passphrase-encrypted HeartSync backup envelope.
///
/// Format v1 (JSON): AES-256-GCM over the existing plaintext backup JSON,
/// key derived with PBKDF2-HMAC-SHA256 (random 16-byte salt, 310,000
/// iterations). The sealed box (nonce + ciphertext + tag) and salt are
/// base64. The passphrase is never stored or logged; losing it means the
/// backup cannot be opened — there is no recovery path, by design.
enum EncryptedBackup {
    static let formatIdentifier = "heartsync-encrypted-backup"
    static let currentVersion = 1
    static let iterations = 310_000
    static let minimumPassphraseLength = 8

    struct Envelope: Codable {
        let format: String
        let version: Int
        let kdf: String
        let iterations: Int
        let salt: String
        let sealedBox: String
    }

    enum BackupCryptoError: LocalizedError, Equatable {
        case passphraseTooShort
        case malformed
        case unsupportedVersion
        case wrongPassphraseOrTampered

        var errorDescription: String? {
            switch self {
            case .passphraseTooShort:
                return "Use a passphrase of at least \(EncryptedBackup.minimumPassphraseLength) characters."
            case .malformed:
                return "This encrypted backup file is malformed and cannot be opened."
            case .unsupportedVersion:
                return "This encrypted backup uses a newer format this version of HeartSync cannot open."
            case .wrongPassphraseOrTampered:
                return "The passphrase is incorrect, or the backup file was changed or damaged. Nothing was restored."
            }
        }
    }

    static func isEncryptedBackup(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { return false }
        return envelope.format == formatIdentifier
    }

    static func encrypt(plaintext: Data, passphrase: String) throws -> Data {
        guard passphrase.count >= minimumPassphraseLength else { throw BackupCryptoError.passphraseTooShort }
        var salt = Data(count: 16)
        let status = salt.withUnsafeMutableBytes { buffer in
            SecRandomCopyBytes(kSecRandomDefault, 16, buffer.baseAddress!)
        }
        guard status == errSecSuccess else { throw BackupCryptoError.malformed }
        let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: iterations)
        let sealed = try AES.GCM.seal(plaintext, using: key)
        guard let combined = sealed.combined else { throw BackupCryptoError.malformed }
        let envelope = Envelope(
            format: formatIdentifier,
            version: currentVersion,
            kdf: "PBKDF2-HMAC-SHA256",
            iterations: iterations,
            salt: salt.base64EncodedString(),
            sealedBox: combined.base64EncodedString()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    static func decrypt(envelopeData: Data, passphrase: String) throws -> Data {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: envelopeData),
              envelope.format == formatIdentifier else { throw BackupCryptoError.malformed }
        guard envelope.version == currentVersion else { throw BackupCryptoError.unsupportedVersion }
        guard envelope.kdf == "PBKDF2-HMAC-SHA256",
              (10_000...2_000_000).contains(envelope.iterations),
              let salt = Data(base64Encoded: envelope.salt), salt.count >= 8,
              let combined = Data(base64Encoded: envelope.sealedBox),
              let sealedBox = try? AES.GCM.SealedBox(combined: combined) else {
            throw BackupCryptoError.malformed
        }
        let key = try deriveKey(passphrase: passphrase, salt: salt, iterations: envelope.iterations)
        do {
            return try AES.GCM.open(sealedBox, using: key)
        } catch {
            throw BackupCryptoError.wrongPassphraseOrTampered
        }
    }

    private static func deriveKey(passphrase: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        var derived = Data(count: 32)
        let passwordBytes = Array(passphrase.utf8)
        let status = derived.withUnsafeMutableBytes { derivedBuffer in
            salt.withUnsafeBytes { saltBuffer in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordBytes, passwordBytes.count,
                    saltBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    derivedBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self), 32
                )
            }
        }
        guard status == kCCSuccess else { throw BackupCryptoError.malformed }
        return SymmetricKey(data: derived)
    }
}
