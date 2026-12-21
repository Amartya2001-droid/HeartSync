import Foundation

struct RemoteProfile: Codable, Equatable, Identifiable {
    let id: UUID
    var displayName: String
    var avatarURL: String?
    var timezone: String

    enum CodingKeys: String, CodingKey {
        case id
        case displayName = "display_name"
        case avatarURL = "avatar_url"
        case timezone
    }
}

struct CoupleMembership: Codable, Equatable {
    let coupleID: UUID
    let userID: UUID
    let role: String

    enum CodingKeys: String, CodingKey {
        case coupleID = "couple_id"
        case userID = "user_id"
        case role
    }
}

struct AuthSession: Codable, Equatable {
    let userID: UUID
    let email: String?
    let accessToken: String
    let refreshToken: String
    let expiresAt: Date

    var isExpired: Bool { expiresAt <= Date() }
}

enum AIFeature: String, Codable, CaseIterable {
    case insights
    case conversationStarters = "conversation_starters"
    case weeklyReport = "weekly_report"
    case conflictAssistant = "conflict_assistant"
    case dateIdeas = "date_ideas"
}

/// AI consent defaults to off: no stored consent means nothing is sent.
struct AIConsentState: Codable, Equatable {
    private(set) var grantedFeatures: Set<AIFeature> = []

    func isGranted(_ feature: AIFeature) -> Bool { grantedFeatures.contains(feature) }

    mutating func set(_ feature: AIFeature, granted: Bool) {
        if granted { grantedFeatures.insert(feature) } else { grantedFeatures.remove(feature) }
    }
}
