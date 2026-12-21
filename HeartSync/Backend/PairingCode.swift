import Foundation

/// Invite codes shared with the SQL RPCs: 8 characters from an unambiguous
/// alphabet (no 0/O/1/I/L), displayed as XXXX-XXXX. The server stores only
/// sha256(normalized code); this type only validates/normalizes client-side
/// so typos fail fast without a network round trip.
enum PairingCode {
    static let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    static let length = 8

    static func normalize(_ raw: String) -> String {
        String(raw.uppercased().filter { $0.isLetter || $0.isNumber })
    }

    static func isValid(_ raw: String) -> Bool {
        let normalized = normalize(raw)
        return normalized.count == length && normalized.allSatisfy { alphabet.contains($0) }
    }

    static func formatted(_ raw: String) -> String? {
        guard isValid(raw) else { return nil }
        let normalized = normalize(raw)
        let split = normalized.index(normalized.startIndex, offsetBy: 4)
        return "\(normalized[..<split])-\(normalized[split...])"
    }

    static func generate(using generator: inout some RandomNumberGenerator) -> String {
        let chars = (0..<length).map { _ in alphabet.randomElement(using: &generator)! }
        return formatted(String(chars))!
    }
}

/// Swift mirror of the RLS visibility rule, for UI decisions and tests.
/// The database policies remain the enforcement point.
enum VisibilityRule {
    static func canRead(authorID: UUID, viewerID: UUID, coupleMemberIDs: Set<UUID>, isPrivate: Bool) -> Bool {
        guard coupleMemberIDs.contains(viewerID) else { return false }
        if isPrivate { return authorID == viewerID }
        return coupleMemberIDs.contains(authorID)
    }
}
