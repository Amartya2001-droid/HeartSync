import XCTest
@testable import HeartSync

/// Pure entitlement/trends logic: no StoreKit daemon, no network.
@MainActor
final class PremiumEntitlementTests: XCTestCase {
    private let productID = StoreManager.premiumProductID
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func facts(
        productID: String? = nil,
        verified: Bool = true,
        revoked: Bool = false,
        expiresIn: TimeInterval? = nil
    ) -> PremiumTransactionFacts {
        PremiumTransactionFacts(
            productID: productID ?? self.productID,
            isVerified: verified,
            revocationDate: revoked ? now.addingTimeInterval(-60) : nil,
            expirationDate: expiresIn.map { now.addingTimeInterval($0) }
        )
    }

    func testLegacyUnsignedCacheCannotUnlockPremiumAtLaunch() {
        let suite = "HeartSync-entitlement-test-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "heartsync.premium.entitlementCache.v1")
        let manager = StoreManager(defaults: defaults, autostart: false)
        XCTAssertFalse(manager.isPremium)
        XCTAssertTrue(manager.isCheckingEntitlements)
        XCTAssertNil(defaults.object(forKey: "heartsync.premium.entitlementCache.v1"))
    }

    func testVerifiedPremiumTransactionGrants() {
        XCTAssertTrue(PremiumEntitlement.grantsEntitlement(facts(), productID: productID, now: now))
        XCTAssertEqual(
            PremiumEntitlement.decision(for: facts(), productID: productID, now: now),
            .grant
        )
    }

    func testUnverifiedTransactionNeverGrantsAndIsIgnored() {
        let unverified = facts(verified: false)
        XCTAssertFalse(PremiumEntitlement.grantsEntitlement(unverified, productID: productID, now: now))
        XCTAssertFalse(PremiumEntitlement.isEntitled(transactions: [unverified], productID: productID, now: now))
        // Ignored, not revoked: an unverified delivery must not lock a paying
        // user either; it stays unfinished for redelivery/verification.
        XCTAssertEqual(
            PremiumEntitlement.decision(for: unverified, productID: productID, now: now),
            .ignore
        )
    }

    func testRevokedTransactionDoesNotGrantAndRevokes() {
        let revoked = facts(revoked: true)
        XCTAssertFalse(PremiumEntitlement.grantsEntitlement(revoked, productID: productID, now: now))
        XCTAssertEqual(
            PremiumEntitlement.decision(for: revoked, productID: productID, now: now),
            .revoke
        )
    }

    func testExpiredTransactionDoesNotGrantAndRevokes() {
        let expired = facts(expiresIn: -1)
        XCTAssertFalse(PremiumEntitlement.grantsEntitlement(expired, productID: productID, now: now))
        XCTAssertEqual(
            PremiumEntitlement.decision(for: expired, productID: productID, now: now),
            .revoke
        )
        // Expiring exactly now is already expired; a future expiry still grants.
        XCTAssertFalse(PremiumEntitlement.grantsEntitlement(facts(expiresIn: 0), productID: productID, now: now))
        XCTAssertTrue(PremiumEntitlement.grantsEntitlement(facts(expiresIn: 60), productID: productID, now: now))
    }

    func testOtherProductNeverGrantsAndIsIgnored() {
        let other = facts(productID: "com.example.other")
        XCTAssertFalse(PremiumEntitlement.grantsEntitlement(other, productID: productID, now: now))
        XCTAssertEqual(
            PremiumEntitlement.decision(for: other, productID: productID, now: now),
            .ignore
        )
    }

    func testEntitlementSetNeedsOneGrantingTransaction() {
        XCTAssertFalse(PremiumEntitlement.isEntitled(transactions: [], productID: productID, now: now))
        XCTAssertFalse(PremiumEntitlement.isEntitled(
            transactions: [facts(revoked: true), facts(verified: false)],
            productID: productID, now: now
        ))
        XCTAssertTrue(PremiumEntitlement.isEntitled(
            transactions: [facts(revoked: true), facts()],
            productID: productID, now: now
        ))
    }

    // MARK: - Extended trends

    func testExtendedTrendsWindowAveragesAndWeekOverWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: now)
        func entry(daysAgo: Int, energy: Int, connection: Int, partner: (Int, Int)? = nil) -> DailyCheckIn {
            DailyCheckIn(
                date: calendar.date(byAdding: .day, value: -daysAgo, to: today)!,
                energy: energy,
                connection: connection,
                note: "",
                intention: "",
                partnerResponse: partner.map {
                    PartnerCheckIn(energy: $0.0, connection: $0.1, note: "", intention: "")
                }
            )
        }
        let history = [
            entry(daysAgo: 0, energy: 4, connection: 5, partner: (2, 3)),
            entry(daysAgo: 3, energy: 2, connection: 3),
            entry(daysAgo: 10, energy: 3, connection: 2, partner: (4, 4)),
            entry(daysAgo: 29, energy: 5, connection: 5),
            entry(daysAgo: 30, energy: 1, connection: 1), // outside the 30-day window
            entry(daysAgo: -1, energy: 1, connection: 1), // future: excluded
        ]
        let trends = ExtendedTrends(history: history, now: now, calendar: calendar)
        XCTAssertEqual(trends.daysCheckedIn, 4)
        XCTAssertEqual(trends.daysTogether, 2)
        XCTAssertEqual(try XCTUnwrap(trends.averageEnergy), 3.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.averageConnection), 3.75, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.partnerAverageEnergy), 3.0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.partnerAverageConnection), 3.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.recentWeekAverageConnection), 4.0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.previousWeekAverageConnection), 2.0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(trends.connectionWeekOverWeekDelta), 2.0, accuracy: 0.001)
    }

    func testExtendedTrendsEmptyHistoryHasNoAverages() {
        let trends = ExtendedTrends(history: [], now: now)
        XCTAssertEqual(trends.daysCheckedIn, 0)
        XCTAssertEqual(trends.daysTogether, 0)
        XCTAssertNil(trends.averageConnection)
        XCTAssertNil(trends.partnerAverageConnection)
        XCTAssertNil(trends.connectionWeekOverWeekDelta)
    }

    func testExtendedTrendsKeepsLatestEntryPerDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: now)
        let earlier = DailyCheckIn(date: today.addingTimeInterval(3600), energy: 1, connection: 1, note: "", intention: "")
        let later = DailyCheckIn(date: today.addingTimeInterval(7200), energy: 5, connection: 5, note: "", intention: "")
        let trends = ExtendedTrends(history: [earlier, later], now: now, calendar: calendar)
        XCTAssertEqual(trends.daysCheckedIn, 1)
        XCTAssertEqual(try XCTUnwrap(trends.averageConnection), 5.0, accuracy: 0.001)
    }
}
