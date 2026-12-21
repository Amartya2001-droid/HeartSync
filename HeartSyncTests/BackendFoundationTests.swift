import XCTest
@testable import HeartSync

final class BackendFoundationTests: XCTestCase {
    func testPairingCodeNormalizationAndValidation() {
        XCTAssertTrue(PairingCode.isValid("abcd-2345"))
        XCTAssertEqual(PairingCode.normalize(" abcd-2345 "), "ABCD2345")
        XCTAssertEqual(PairingCode.formatted("abcd2345"), "ABCD-2345")
        XCTAssertFalse(PairingCode.isValid("ABCD-234"))      // too short
        XCTAssertFalse(PairingCode.isValid("ABCD-23456"))    // too long
        XCTAssertFalse(PairingCode.isValid("ABCO-2345"))     // O excluded
        XCTAssertFalse(PairingCode.isValid("ABC1-2345"))     // 1 excluded
        XCTAssertNil(PairingCode.formatted("nope"))
    }

    func testPairingCodeGenerationUsesAlphabet() {
        var generator = SeededGenerator(seed: 42)
        for _ in 0..<50 {
            XCTAssertTrue(PairingCode.isValid(PairingCode.generate(using: &generator)))
        }
    }

    func testVisibilityRuleMirrorsRLS() {
        let me = UUID(), partner = UUID(), outsider = UUID()
        let members: Set<UUID> = [me, partner]
        XCTAssertTrue(VisibilityRule.canRead(authorID: partner, viewerID: me, coupleMemberIDs: members, isPrivate: false))
        XCTAssertFalse(VisibilityRule.canRead(authorID: partner, viewerID: me, coupleMemberIDs: members, isPrivate: true))
        XCTAssertTrue(VisibilityRule.canRead(authorID: me, viewerID: me, coupleMemberIDs: members, isPrivate: true))
        XCTAssertFalse(VisibilityRule.canRead(authorID: me, viewerID: outsider, coupleMemberIDs: members, isPrivate: false))
    }

    func testConflictResolverLastWriteWinsWithDeviceTieBreak() {
        let id = UUID()
        let older = SyncRecord(id: id, table: "check_ins", payload: Data("old".utf8),
                               updatedAt: Date(timeIntervalSince1970: 100), deviceID: "b")
        let newer = SyncRecord(id: id, table: "check_ins", payload: Data("new".utf8),
                               updatedAt: Date(timeIntervalSince1970: 200), deviceID: "a")
        XCTAssertEqual(ConflictResolver.winner(local: older, remote: newer), newer)
        let tieB = SyncRecord(id: id, table: "check_ins", payload: Data("b".utf8),
                              updatedAt: Date(timeIntervalSince1970: 200), deviceID: "b")
        XCTAssertEqual(ConflictResolver.winner(local: newer, remote: tieB), tieB)
        XCTAssertEqual(ConflictResolver.winner(local: tieB, remote: newer), tieB)
    }

    func testOutboxReplacesOlderQueuedRecord() {
        let defaults = UserDefaults(suiteName: "BackendFoundationTests.outbox")!
        defaults.removePersistentDomain(forName: "BackendFoundationTests.outbox")
        let outbox = SyncOutbox(defaults: defaults)
        let id = UUID()
        outbox.enqueue(SyncRecord(id: id, table: "notes", payload: Data("1".utf8),
                                  updatedAt: Date(timeIntervalSince1970: 1), deviceID: "a"))
        outbox.enqueue(SyncRecord(id: id, table: "notes", payload: Data("2".utf8),
                                  updatedAt: Date(timeIntervalSince1970: 2), deviceID: "a"))
        XCTAssertEqual(outbox.records.count, 1)
        XCTAssertEqual(outbox.records.first?.payload, Data("2".utf8))
        // Persisted across instances.
        XCTAssertEqual(SyncOutbox(defaults: defaults).records.count, 1)
    }

    func testLocalMigrationSkipsSampleDataAndPreservesPartnerContext() {
        let couple = UUID(), author = UUID()
        var state = StoredHeartSyncState(
            partner: PartnerProfile(name: "Sam", milestone: "m", supportFocus: "s"),
            history: [DailyCheckIn(
                date: Date(timeIntervalSince1970: 1_700_000_000), energy: 4, connection: 5,
                note: "Good day", intention: "Walk",
                partnerResponse: PartnerCheckIn(energy: 3, connection: 4, note: "Tired", intention: ""))],
            draft: CheckInDraft(), containsSampleData: false)
        let payloads = LocalDataMigration.checkInPayloads(
            from: state, coupleID: couple, authorID: author, deviceID: "dev")
        XCTAssertEqual(payloads.count, 1)
        XCTAssertEqual(payloads.first?.authorID, author)
        XCTAssertTrue(payloads.first?.note.contains("shared device") ?? false)
        XCTAssertTrue(payloads.first?.note.contains("Tired") ?? false)

        state.containsSampleData = true
        XCTAssertTrue(LocalDataMigration.checkInPayloads(
            from: state, coupleID: couple, authorID: author, deviceID: "dev").isEmpty)
    }

    func testConfigPlaceholdersAreUnconfigured() {
        XCTAssertFalse(SupabaseConfig(url: URL(string: "https://YOUR_PROJECT_REF.supabase.co")!,
                                      anonKey: "YOUR_ANON_KEY").isConfigured)
        XCTAssertFalse(SupabaseConfig(url: URL(string: "https://abc.supabase.co")!,
                                      anonKey: "$(SUPABASE_ANON_KEY)").isConfigured)
        XCTAssertTrue(SupabaseConfig(url: URL(string: "https://abc.supabase.co")!,
                                     anonKey: "anon-key").isConfigured)
    }

    func testAIConsentDefaultsOff() {
        var consent = AIConsentState()
        for feature in AIFeature.allCases {
            XCTAssertFalse(consent.isGranted(feature))
        }
        consent.set(.insights, granted: true)
        XCTAssertTrue(consent.isGranted(.insights))
        XCTAssertFalse(consent.isGranted(.weeklyReport))
        consent.set(.insights, granted: false)
        XCTAssertFalse(consent.isGranted(.insights))
    }

    func testBackendErrorMapping() {
        XCTAssertEqual(BackendError.fromServerMessage("invalid_code"), .invalidInviteCode)
        XCTAssertEqual(BackendError.fromServerMessage("already_paired"), .alreadyPaired)
        XCTAssertEqual(BackendError.fromServerMessage("rate_limited"), .rateLimited)
    }

    func testAppleNonceHashIsStableHex() {
        let hash = AppleNonce.sha256("test-nonce")
        XCTAssertEqual(hash.count, 64)
        XCTAssertEqual(hash, AppleNonce.sha256("test-nonce"))
        XCTAssertNotEqual(hash, AppleNonce.sha256("other"))
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
}
