import Foundation

/// Maps the existing local-first store into sync payloads once a couple
/// exists. Rules that keep this honest:
/// - Sample/demo data never uploads.
/// - The signed-in user authors their own check-ins. A partner response
///   recorded on this shared device is NOT attributed to the partner's
///   account; it is preserved inside the note as legacy context instead.
/// - Row ids are the existing local UUIDs, so re-running is idempotent.
enum LocalDataMigration {
    struct RemoteCheckIn: Codable, Equatable {
        let id: UUID
        let coupleID: UUID
        let authorID: UUID
        let checkinDate: String
        let energy: Int
        let connection: Int
        let note: String
        let intention: String
        let visibility: String
        let deviceID: String

        enum CodingKeys: String, CodingKey {
            case id, energy, connection, note, intention, visibility
            case coupleID = "couple_id"
            case authorID = "author_id"
            case checkinDate = "checkin_date"
            case deviceID = "device_id"
        }
    }

    static func checkInPayloads(
        from state: StoredHeartSyncState,
        coupleID: UUID,
        authorID: UUID,
        deviceID: String,
        calendar: Calendar = .current
    ) -> [RemoteCheckIn] {
        guard !state.containsSampleData else { return [] }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return state.history.map { entry in
            var note = entry.note
            if let partner = entry.partnerResponse {
                let legacy = "Partner response recorded on shared device before pairing: "
                    + "energy \(partner.energy)/5, connection \(partner.connection)/5"
                    + (partner.note.isEmpty ? "" : " — \(partner.note)")
                note = note.isEmpty ? legacy : note + "\n\n" + legacy
            }
            return RemoteCheckIn(
                id: entry.id, coupleID: coupleID, authorID: authorID,
                checkinDate: formatter.string(from: entry.date),
                energy: entry.energy, connection: entry.connection,
                note: String(note.prefix(2000)),
                intention: String(entry.intention.prefix(500)),
                visibility: "shared", deviceID: deviceID)
        }
    }

    /// Queue every mapped row into the outbox; returns how many were queued.
    @MainActor
    static func enqueueMigration(
        state: StoredHeartSyncState,
        coupleID: UUID,
        authorID: UUID,
        engine: SyncEngine,
        deviceID: String
    ) -> Int {
        let payloads = checkInPayloads(from: state, coupleID: coupleID,
                                        authorID: authorID, deviceID: deviceID)
        let encoder = JSONEncoder()
        for payload in payloads {
            guard let data = try? encoder.encode([payload]) else { continue }
            engine.queue(table: "check_ins", id: payload.id, payload: data)
        }
        return payloads.count
    }
}
