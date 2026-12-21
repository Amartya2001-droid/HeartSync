import Foundation

/// Planned monetization (Sprint 6 wires StoreKit products + server
/// verification). One membership covers both partners because the
/// entitlement row hangs off the couple, not a person. Lifetime keeps a
/// monthly AI allowance so recurring AI cost stays bounded.
enum PremiumPlan: String, CaseIterable {
    case monthly
    case annual
    case lifetime

    var productID: String {
        switch self {
        case .monthly: return "com.amartyakarmakar.heartsync.premium.monthly"
        case .annual: return "com.amartyakarmakar.heartsync.premium.annual"
        case .lifetime: return "com.amartyakarmakar.heartsync.premium.lifetime"
        }
    }

    /// Proposed CAD pricing, subject to validation; StoreKit is price truth.
    var proposedPriceCAD: Decimal {
        switch self {
        case .monthly: return Decimal(string: "6.99")!
        case .annual: return Decimal(string: "39.99")!
        case .lifetime: return Decimal(string: "99.99")!
        }
    }

    var monthlyAIAllowance: Int? {
        switch self {
        case .monthly, .annual: return nil // unlimited while subscribed
        case .lifetime: return 100
        }
    }
}

enum PremiumFeature: String, CaseIterable {
    case dailyCheckIns, partnerSync, basicHistory
    case advancedAnalytics, unlimitedAIInsights, personalizedDateIdeas
    case premiumConversationPacks, advancedReports

    var isFree: Bool {
        switch self {
        case .dailyCheckIns, .partnerSync, .basicHistory: return true
        default: return false
        }
    }
}
