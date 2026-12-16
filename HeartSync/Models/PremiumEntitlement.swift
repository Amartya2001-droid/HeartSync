import Foundation

/// The facts about one StoreKit transaction that decide Premium entitlement.
///
/// This is deliberately a plain value type with no StoreKit dependency, so the
/// entitlement rules can be unit-tested without a StoreKit daemon. `StoreManager`
/// maps verified/unverified `Transaction` results into these facts; only facts
/// from a `.verified` result may ever grant Premium.
struct PremiumTransactionFacts: Equatable {
    let productID: String
    /// True only when StoreKit's JWS verification succeeded (`.verified`).
    let isVerified: Bool
    /// Set when Apple refunded/revoked the purchase (e.g. Family Sharing removal).
    let revocationDate: Date?
    /// Non-consumables do not expire, but the rule is honoured if one is present.
    let expirationDate: Date?

    init(
        productID: String,
        isVerified: Bool,
        revocationDate: Date? = nil,
        expirationDate: Date? = nil
    ) {
        self.productID = productID
        self.isVerified = isVerified
        self.revocationDate = revocationDate
        self.expirationDate = expirationDate
    }
}

enum PremiumEntitlement {
    /// What a single incoming transaction (purchase result or `Transaction.updates`
    /// delivery) should do to the current entitlement state.
    enum UpdateDecision: Equatable {
        /// Verified, current purchase of the Premium product: unlock.
        case grant
        /// Verified Premium transaction that was revoked or has expired: lock.
        case revoke
        /// Another product, or an unverified transaction: never changes state.
        /// Unverified transactions are left unfinished so StoreKit can redeliver
        /// them for verification later instead of being silently dropped.
        case ignore
    }

    static func grantsEntitlement(
        _ facts: PremiumTransactionFacts,
        productID: String,
        now: Date
    ) -> Bool {
        guard facts.isVerified, facts.productID == productID else { return false }
        guard facts.revocationDate == nil else { return false }
        if let expirationDate = facts.expirationDate, expirationDate <= now { return false }
        return true
    }

    /// Entitlement from a set of current transactions (e.g. `Transaction.currentEntitlements`).
    /// Any single granting transaction is enough; unverified entries never count.
    static func isEntitled(
        transactions: [PremiumTransactionFacts],
        productID: String,
        now: Date
    ) -> Bool {
        transactions.contains { grantsEntitlement($0, productID: productID, now: now) }
    }

    static func decision(
        for facts: PremiumTransactionFacts,
        productID: String,
        now: Date
    ) -> UpdateDecision {
        guard facts.productID == productID, facts.isVerified else { return .ignore }
        return grantsEntitlement(facts, productID: productID, now: now) ? .grant : .revoke
    }
}

/// Premium-only extended trends: a 30-day view over the same local check-ins.
///
/// The free weekly story/summary is unchanged; this adds the longer window,
/// both perspectives' averages, days checked in together, and the change in
/// average connection between the last 7 days and the 7 days before that.
/// Pure value computation over `DailyCheckIn` so it is unit-testable.
struct ExtendedTrends: Equatable {
    static let windowDays = 30

    let daysCheckedIn: Int
    let daysTogether: Int
    let averageEnergy: Double?
    let averageConnection: Double?
    let partnerAverageEnergy: Double?
    let partnerAverageConnection: Double?
    let recentWeekAverageConnection: Double?
    let previousWeekAverageConnection: Double?

    /// Recent-week minus previous-week average connection, when both exist.
    var connectionWeekOverWeekDelta: Double? {
        guard let recentWeekAverageConnection, let previousWeekAverageConnection else { return nil }
        return recentWeekAverageConnection - previousWeekAverageConnection
    }

    init(history: [DailyCheckIn], now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        // Latest entry per calendar day inside the window, future entries excluded —
        // the same day rule Home's seven-day strip uses.
        var byDay: [Date: DailyCheckIn] = [:]
        for entry in history {
            let day = calendar.startOfDay(for: entry.date)
            guard day <= today,
                  let offset = calendar.dateComponents([.day], from: day, to: today).day,
                  offset < Self.windowDays else { continue }
            if let existing = byDay[day], existing.date >= entry.date { continue }
            byDay[day] = entry
        }
        let entries = byDay.values.sorted { $0.date < $1.date }
        daysCheckedIn = entries.count
        daysTogether = entries.filter { $0.partnerResponse != nil }.count
        averageEnergy = Self.average(entries.map { Double($0.energy) })
        averageConnection = Self.average(entries.map { Double($0.connection) })
        let partnerEntries = entries.compactMap(\.partnerResponse)
        partnerAverageEnergy = Self.average(partnerEntries.map { Double($0.energy) })
        partnerAverageConnection = Self.average(partnerEntries.map { Double($0.connection) })

        func weekAverageConnection(daysAgo range: Range<Int>) -> Double? {
            let values = byDay.compactMap { day, entry -> Double? in
                guard let offset = calendar.dateComponents([.day], from: day, to: today).day,
                      range.contains(offset) else { return nil }
                return Double(entry.connection)
            }
            return Self.average(values)
        }
        recentWeekAverageConnection = weekAverageConnection(daysAgo: 0..<7)
        previousWeekAverageConnection = weekAverageConnection(daysAgo: 7..<14)
    }

    private static func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }
}
