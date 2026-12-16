import XCTest
@testable import HeartSync

final class EncryptedBackupTests: XCTestCase {
    private let passphrase = "correct horse battery"

    func testRoundTrip() throws {
        let plaintext = Data(#"{"partner":"sample"}"#.utf8)
        let encrypted = try EncryptedBackup.encrypt(plaintext: plaintext, passphrase: passphrase)
        XCTAssertTrue(EncryptedBackup.isEncryptedBackup(String(decoding: encrypted, as: UTF8.self)))
        XCTAssertFalse(String(decoding: encrypted, as: UTF8.self).contains("sample"))
        XCTAssertEqual(try EncryptedBackup.decrypt(envelopeData: encrypted, passphrase: passphrase), plaintext)
    }

    func testWrongPassphraseFails() throws {
        let encrypted = try EncryptedBackup.encrypt(plaintext: Data("secret".utf8), passphrase: passphrase)
        XCTAssertThrowsError(try EncryptedBackup.decrypt(envelopeData: encrypted, passphrase: "wrong passphrase")) { error in
            XCTAssertEqual(error as? EncryptedBackup.BackupCryptoError, .wrongPassphraseOrTampered)
        }
    }

    func testTamperedCiphertextFails() throws {
        var envelope = try JSONDecoder().decode(
            EncryptedBackup.Envelope.self,
            from: EncryptedBackup.encrypt(plaintext: Data("secret".utf8), passphrase: passphrase)
        )
        var sealed = try XCTUnwrap(Data(base64Encoded: envelope.sealedBox))
        sealed[sealed.count - 1] ^= 0x01
        envelope = EncryptedBackup.Envelope(
            format: envelope.format, version: envelope.version, kdf: envelope.kdf,
            iterations: envelope.iterations, salt: envelope.salt,
            sealedBox: sealed.base64EncodedString()
        )
        let tampered = try JSONEncoder().encode(envelope)
        XCTAssertThrowsError(try EncryptedBackup.decrypt(envelopeData: tampered, passphrase: passphrase)) { error in
            XCTAssertEqual(error as? EncryptedBackup.BackupCryptoError, .wrongPassphraseOrTampered)
        }
    }

    func testShortPassphraseRejected() {
        XCTAssertThrowsError(try EncryptedBackup.encrypt(plaintext: Data("x".utf8), passphrase: "short")) { error in
            XCTAssertEqual(error as? EncryptedBackup.BackupCryptoError, .passphraseTooShort)
        }
    }

    func testMalformedAndLegacyDetection() {
        XCTAssertFalse(EncryptedBackup.isEncryptedBackup(#"{"schemaVersion":1}"#))
        XCTAssertThrowsError(try EncryptedBackup.decrypt(envelopeData: Data("not json".utf8), passphrase: passphrase)) { error in
            XCTAssertEqual(error as? EncryptedBackup.BackupCryptoError, .malformed)
        }
    }

    func testEachEncryptionUsesFreshSalt() throws {
        let a = try EncryptedBackup.encrypt(plaintext: Data("same".utf8), passphrase: passphrase)
        let b = try EncryptedBackup.encrypt(plaintext: Data("same".utf8), passphrase: passphrase)
        XCTAssertNotEqual(a, b)
    }
}
