import Foundation

/// One row waiting to sync. Payload is the PostgREST JSON body for an upsert.
struct SyncRecord: Codable, Equatable, Identifiable {
    let id: UUID
    let table: String
    let payload: Data
    let updatedAt: Date
    let deviceID: String
    var deletedAt: Date?
}

/// Last-write-wins on updated_at; device id breaks ties deterministically so
/// both phones converge on the same winner without a server round trip.
enum ConflictResolver {
    static func winner(local: SyncRecord, remote: SyncRecord) -> SyncRecord {
        if local.updatedAt != remote.updatedAt {
            return local.updatedAt > remote.updatedAt ? local : remote
        }
        return local.deviceID >= remote.deviceID ? local : remote
    }
}

/// Persistent outbox: writes land here first (offline-safe), then flush in
/// order when a session + network are available. Newer record for the same
/// row replaces the queued one.
final class SyncOutbox {
    private let defaults: UserDefaults
    private let key = "heartsync.sync.outbox.v1"
    private(set) var records: [SyncRecord] = []

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode([SyncRecord].self, from: data) {
            records = decoded
        }
    }

    func enqueue(_ record: SyncRecord) {
        if let index = records.firstIndex(where: { $0.id == record.id && $0.table == record.table }) {
            records[index] = ConflictResolver.winner(local: records[index], remote: record)
        } else {
            records.append(record)
        }
        persist()
    }

    func remove(id: UUID, table: String) {
        records.removeAll { $0.id == id && $0.table == table }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: key)
        }
    }
}

protocol RealtimeSubscription {
    func start(coupleID: UUID, onChange: @escaping (String) -> Void)
    func stop()
}

/// Placeholder until the Supabase project exists; Sprint 2 wires the
/// Realtime websocket. Polling on foreground covers the gap meanwhile.
final class UnconfiguredRealtime: RealtimeSubscription {
    func start(coupleID: UUID, onChange: @escaping (String) -> Void) {}
    func stop() {}
}

@MainActor
final class SyncEngine: ObservableObject {
    @Published private(set) var pendingCount: Int
    @Published private(set) var lastError: String?

    private let outbox: SyncOutbox
    private let deviceID: String

    init(outbox: SyncOutbox = SyncOutbox(), deviceID: String = SyncEngine.stableDeviceID()) {
        self.outbox = outbox
        self.deviceID = deviceID
        self.pendingCount = outbox.records.count
    }

    nonisolated static func stableDeviceID(defaults: UserDefaults = .standard) -> String {
        let key = "heartsync.deviceID"
        if let existing = defaults.string(forKey: key) { return existing }
        let created = UUID().uuidString
        defaults.set(created, forKey: key)
        return created
    }

    func queue(table: String, id: UUID, payload: Data, updatedAt: Date = Date()) {
        outbox.enqueue(SyncRecord(id: id, table: table, payload: payload,
                                  updatedAt: updatedAt, deviceID: deviceID))
        pendingCount = outbox.records.count
    }

    /// Flush queued rows through the REST client. Stops at the first failure
    /// so ordering is preserved; the rest stay queued for the next attempt.
    func flush(client: SupabaseRESTClient, session: AuthSession) async {
        for record in outbox.records {
            do {
                try await client.upsert(session: session, table: record.table, payload: record.payload)
                outbox.remove(id: record.id, table: record.table)
            } catch {
                lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                break
            }
        }
        pendingCount = outbox.records.count
        if pendingCount == 0 { lastError = nil }
    }
}
