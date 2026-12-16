import SwiftUI
#if DEBUG
import UIKit
#endif

@main
struct HeartSyncApp: App {
    @StateObject private var store: HeartSyncStore
    private let defaults: UserDefaults

    init() {
        var storage = UserDefaults.standard
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--ui-testing") {
            // Deterministic UI tests: sheet/tab transitions complete without
            // animation timing races on hosted simulators. DEBUG + explicit
            // UI-testing launch only; Release behaviour is unchanged.
            UIView.setAnimationsEnabled(false)
            let suite = "HeartSync.UITests"
            storage = UserDefaults(suiteName: suite)!
            if arguments.contains("--reset") { storage.removePersistentDomain(forName: suite) }
            if arguments.contains("--unreadable-state") {
                storage.set(Data("QA unreadable state fixture".utf8), forKey: "heartsync.state.v1")
            }
            if arguments.contains("--skip-onboarding") {
                storage.set(false, forKey: "heartsync.shouldShowOnboarding")
                storage.set(true, forKey: "heartsync.hasAcknowledgedEmptyHistory")
            }
        }
        #endif
        defaults = storage
        let initialStore = HeartSyncStore(defaults: storage)
        #if DEBUG
        if arguments.contains("--ui-testing"), arguments.contains("--samples") {
            initialStore.resetDemoData()
            if arguments.contains("--paired-samples") {
                initialStore.submitPartnerCheckIn(energy: 4, connection: 4, note: "Fictional partner perspective", intention: "Listen together")
            }
        }
        #endif
        #if DEBUG
        if arguments.contains("--ui-testing"), arguments.contains("--samples"), arguments.contains("--paired-samples"),
           let token = ProcessInfo.processInfo.environment["HEARTSYNC_UI_BACKUP_FIXTURE_ID"],
           let document = initialStore.prepareBackupFile() {
            do {
                let directory = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                // Isolation: remove only this harness's own fictional QA
                // fixtures from earlier runs so the native picker list does
                // not grow run over run (a long list pushes the target file
                // below the fold and makes enumeration timing-dependent).
                // Real user documents are never touched: the prefix is
                // reserved for UI-test fixtures and this runs only under
                // --ui-testing --reset with fictional paired samples.
                if arguments.contains("--reset") {
                    try HeartSyncUITestBackupFiles.removePreviousFixtures(in: directory)
                }
                _ = try HeartSyncUITestBackupFiles.write(in: directory, token: token, backup: document.data)
            } catch {
                assertionFailure("Could not prepare isolated fictional backup fixtures: \(error)")
            }
        }
        #endif
        _store = StateObject(wrappedValue: initialStore)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .defaultAppStorage(defaults)
        }
    }
}

#if DEBUG
/// Only invoked by the explicit UI-testing + fictional paired-samples launch above.
/// Unique names and no-overwrite writes leave any existing documents untouched.
enum HeartSyncUITestBackupFiles {
    static func write(in directory: URL, token: String, backup: Data) throws -> [URL] {
        guard let identifier = UUID(uuidString: token) else { throw CocoaError(.fileWriteInvalidFileName) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stem = "HeartSync-QA-" + identifier.uuidString
        let valid = directory.appendingPathComponent(stem + ".json")
        let invalid = directory.appendingPathComponent(stem + "-invalid.json")
        try backup.write(to: valid, options: .withoutOverwriting)
        try Data("{\"invalid\":true}".utf8).write(to: invalid, options: .withoutOverwriting)
        return [valid, invalid]
    }

    static func removePreviousFixtures(in directory: URL) throws {
        let contents = try FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)
        for url in contents where url.lastPathComponent.hasPrefix("HeartSync-QA-")
            && url.pathExtension == "json" {
            try FileManager.default.removeItem(at: url)
        }
    }
}
#endif
