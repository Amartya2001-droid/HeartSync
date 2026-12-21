import XCTest
import UIKit
@testable import HeartSync

@MainActor
final class HeartSyncStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "HeartSyncStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        HeartSyncStore(defaults: defaults).resetDemoData()
    }

    func testTodaySaveRejectsInvalidProfileWithoutChangingHistory() {
        let store = HeartSyncStore(defaults: defaults)
        let before = store.history
        store.partner.name = String(repeating: "x", count: 201)
        XCTAssertFalse(store.submitCheckIn())
        XCTAssertEqual(store.history, before)
        XCTAssertEqual(HeartSyncStore(defaults: defaults).history, before)
    }

    func testEditingTodayKeepsTheOriginalMomentIdentity() throws {
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(store.submitCheckIn())
        let before = try XCTUnwrap(store.todayCheckIn)
        store.todayNote = "Edited reflection."
        XCTAssertTrue(store.submitCheckIn())
        XCTAssertEqual(store.todayCheckIn?.id, before.id)
        XCTAssertEqual(store.todayCheckIn?.date, before.date)
        XCTAssertEqual(store.todayCheckIn?.note, "Edited reflection.")
    }

    func testPartnerSaveFailureNeverPretendsTheSecondResponseWasSaved() {
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(store.submitCheckIn())
        let before = store.history
        store.todayNote = String(repeating: "x", count: 2001)
        XCTAssertFalse(store.submitPartnerCheckIn(energy: 3, connection: 4, note: "", intention: ""))
        XCTAssertEqual(store.history, before)
        XCTAssertEqual(HeartSyncStore(defaults: defaults).history, before)
    }

    func testDeletingMomentsChecksOffsetsAndLeavesInvalidStateUntouched() {
        let store = HeartSyncStore(defaults: defaults)
        let before = store.history
        XCTAssertFalse(store.deleteCheckIns(at: IndexSet(integer: before.count), from: before))
        XCTAssertEqual(store.history, before)
        store.todayNote = String(repeating: "x", count: 2001)
        XCTAssertFalse(store.deleteCheckIns(at: IndexSet(integer: 0), from: before))
        XCTAssertEqual(store.history, before)
    }

    func testReopeningASavedMomentReplacesAnInvalidDraftAsOneSnapshot() {
        let store = HeartSyncStore(defaults: defaults)
        store.todayNote = "Saved reflection."
        XCTAssertTrue(store.submitCheckIn())
        store.todayNote = String(repeating: "x", count: 2001)
        store.loadTodayCheckInIntoDraft()
        XCTAssertEqual(store.todayNote, "Saved reflection.")
        XCTAssertEqual(HeartSyncStore(defaults: defaults).todayNote, "Saved reflection.")
    }

    func testClearDraftDoesNotDiscardTextWhenFullStateCannotBeSaved() {
        let store = HeartSyncStore(defaults: defaults)
        store.todayNote = "Keep this if the reset cannot save."
        store.partner.name = String(repeating: "x", count: 201)
        XCTAssertFalse(store.clearDraft())
        XCTAssertEqual(store.todayNote, "Keep this if the reset cannot save.")
    }

    func testBackupPreviewLatestMomentDoesNotDependOnJSONOrder() throws {
        let store = HeartSyncStore(defaults: defaults)
        let data = Data(store.backupExportText.utf8)
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let history = try XCTUnwrap(payload["history"] as? [[String: Any]])
        XCTAssertGreaterThan(history.count, 1)
        payload["history"] = Array(history.reversed())
        let reordered = try JSONSerialization.data(withJSONObject: payload)
        let text = try XCTUnwrap(String(data: reordered, encoding: .utf8))
        XCTAssertEqual(store.backupPreviewSummary(for: text), store.backupPreviewSummary(for: store.backupExportText))
    }

    func testWeeklySummaryUsesLatestRecordedReflectionEvenWithoutATodayEntry() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today))
        let store = HeartSyncStore(defaults: defaults)
        let data = Data(store.backupExportText.utf8)
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        payload["history"] = [[
            "id": UUID().uuidString, "date": ISO8601DateFormatter().string(from: yesterday),
            "energy": 3, "connection": 4, "note": "Yesterday’s recorded reflection.", "intention": ""
        ]]
        let serialized = try JSONSerialization.data(withJSONObject: payload)
        XCTAssertTrue(store.restoreFromBackupText(String(decoding: serialized, as: UTF8.self)).isSuccess)
        XCTAssertTrue(store.weeklySummaryText.contains("Yesterday’s recorded reflection."))
    }

    func testWhitespaceCannotBypassThePastedBackupSizeLimit() {
        let store = HeartSyncStore(defaults: defaults)
        let before = store.history
        let tooLarge = store.backupExportText + String(repeating: " ", count: HeartSyncBackupDocument.maximumByteCount)
        XCTAssertFalse(store.canReviewBackupText(tooLarge))
        XCTAssertTrue(store.backupPreviewSummary(for: tooLarge).contains("over 5 MB"))
        XCTAssertFalse(store.restoreFromBackupText(tooLarge).isSuccess)
        XCTAssertEqual(store.history, before)
    }

    override func tearDown() {
        if let suiteName {
            defaults.removePersistentDomain(forName: suiteName)
        }
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testBackupPickerFixturesUseUniqueNamesAndNeverOverwriteDocuments() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let token = UUID().uuidString
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        let files = try HeartSyncUITestBackupFiles.write(in: folder, token: token, backup: document.data)
        XCTAssertEqual(files.count, 2)
        XCTAssertEqual(try Data(contentsOf: files[0]), document.data)
        XCTAssertTrue(store.canReviewBackupText(try HeartSyncBackupDocument.readContents(from: files[0])))
        XCTAssertFalse(store.canReviewBackupText(try HeartSyncBackupDocument.readContents(from: files[1])))
        XCTAssertThrowsError(try HeartSyncUITestBackupFiles.write(in: folder, token: token, backup: Data("replacement".utf8)))
        XCTAssertEqual(try Data(contentsOf: files[0]), document.data)
    }

    func testBackupPickerFixturesRejectPathLikeTokensWithoutWriting() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertThrowsError(try HeartSyncUITestBackupFiles.write(in: folder, token: "../outside", backup: Data()))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func testBackupPickerFixtureCleanupRemovesOnlyQAFixtures() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let qa = folder.appendingPathComponent("HeartSync-QA-" + UUID().uuidString + ".json")
        let qaExport = folder.appendingPathComponent("HeartSync-QA-export-" + UUID().uuidString + ".json")
        let userBackup = folder.appendingPathComponent("HeartSync-backup.json")
        let other = folder.appendingPathComponent("notes.txt")
        for url in [qa, qaExport, userBackup, other] { try Data("{}".utf8).write(to: url) }
        try HeartSyncUITestBackupFiles.removePreviousFixtures(in: folder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: qa.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: qaExport.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: userBackup.path),
                      "Cleanup must never remove a real user backup")
        XCTAssertTrue(FileManager.default.fileExists(atPath: other.path))
    }

    func testAppBundlesItsPrivacyManifestWithAppOwnedDefaultsReason() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((plist["NSPrivacyTrackingDomains"] as? [String])?.count, 0)
        let collected = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertEqual(collected.count, 4)
        XCTAssertEqual(Set(collected.compactMap { $0["NSPrivacyCollectedDataType"] as? String }), [
            "NSPrivacyCollectedDataTypeName",
            "NSPrivacyCollectedDataTypeEmailAddress",
            "NSPrivacyCollectedDataTypeUserID",
            "NSPrivacyCollectedDataTypeOtherUserContent"
        ])
        XCTAssertTrue(collected.allSatisfy { ($0["NSPrivacyCollectedDataTypeTracking"] as? Bool) == false })
        let entries = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries.first?["NSPrivacyAccessedAPIType"] as? String, "NSPrivacyAccessedAPICategoryUserDefaults")
        XCTAssertEqual(entries.first?["NSPrivacyAccessedAPITypeReasons"] as? [String], ["CA92.1"])
    }

    func testVerificationRereadsFileAndNeverRestoresOrMarksExported() async throws {
        defaults.removeObject(forKey: "heartsync.backup.lastExportedAt")
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try document.data.write(to: url)
        let before = defaults.dictionaryRepresentation() as NSDictionary
        let matching = await store.verifyBackupFile(at: url)
        XCTAssertEqual(matching, .matches)
        XCTAssertEqual(try Data(contentsOf: url), document.data, "Verification must not rewrite the selected file")
        XCTAssertEqual(defaults.dictionaryRepresentation() as NSDictionary, before)
        XCTAssertFalse(store.hasCurrentBackupExport)
        store.todayNote = "Changed current state, not the file"
        let changed = await store.verifyBackupFile(at: url)
        XCTAssertEqual(changed, .mismatches, "Unknown file age must not be called stale")
        try Data("invalid replacement".utf8).write(to: url, options: .atomic)
        let reread = await store.verifyBackupFile(at: url)
        XCTAssertEqual(reread, .unverifiable, "Do not reuse an earlier preview")
        XCTAssertEqual(store.todayNote, "Changed current state, not the file")
        XCTAssertNil(defaults.object(forKey: "heartsync.backup.lastExportedAt"))
    }

    func testVerificationRecognizesKnownEarlierSuccessfulFileExport() async throws {
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try document.data.write(to: url)
        XCTAssertTrue(store.completeBackupFileExport(document))
        store.todayNote = "Newer draft"
        let before = defaults.dictionaryRepresentation() as NSDictionary
        let result = await store.verifyBackupFile(at: url)
        XCTAssertEqual(result, .stale)
        XCTAssertEqual(defaults.dictionaryRepresentation() as NSDictionary, before)
        XCTAssertFalse(store.hasCurrentBackupExport)
    }

    func testVerificationIgnoresJSONFormattingExportLabelAndHistoryOrder() async throws {
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: document.data) as? [String: Any])
        json["exportedAt"] = "Unknown origin and date"
        json["history"] = (json["history"] as? [[String: Any]])?.reversed().map { $0 }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let result = await store.verifyBackupFile(at: url)
        XCTAssertEqual(result, .matches)
    }

    func testVerificationRejectsUnreadableFilesAndRecoveryState() async throws {
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        let missing = await store.verifyBackupFile(at: url)
        XCTAssertEqual(missing, .unverifiable)
        for data in [Data(), Data([0xff]), Data(repeating: 0x61, count: HeartSyncBackupDocument.maximumByteCount + 1), Data("{}".utf8)] {
            try data.write(to: url, options: .atomic)
            let invalid = await store.verifyBackupFile(at: url)
            XCTAssertEqual(invalid, .unverifiable)
        }
        try document.data.write(to: url, options: .atomic)
        store.todayEnergy = 9
        let invalidCurrent = await store.verifyBackupFile(at: url)
        XCTAssertEqual(invalidCurrent, .unverifiable)
        let corrupt = Data("Unreadable state".utf8)
        defaults.set(corrupt, forKey: "heartsync.state.v1")
        let recovery = HeartSyncStore(defaults: defaults)
        let result = await recovery.verifyBackupFile(at: url)
        XCTAssertEqual(result, .unverifiable)
        XCTAssertEqual(defaults.data(forKey: "heartsync.state.v1"), corrupt)
    }

    func testVerificationInvalidatesAfterEditsAndDoesNotInferAgeAfterRelaunch() async throws {
        let store = HeartSyncStore(defaults: defaults)
        let document = try XCTUnwrap(store.prepareBackupFile())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try document.data.write(to: url)
        XCTAssertTrue(store.completeBackupFileExport(document))
        let match = await store.verifyBackupFile(at: url)
        XCTAssertEqual(match, .matches)
        XCTAssertTrue(try XCTUnwrap(store.backupVerificationMessage).contains("matches local data"))
        store.todayNote = "Edited after verification"
        XCTAssertTrue(try XCTUnwrap(store.backupVerificationMessage).contains("changed since verification"))
        let relaunched = HeartSyncStore(defaults: defaults)
        let result = await relaunched.verifyBackupFile(at: url)
        XCTAssertEqual(result, .mismatches, "An export timestamp alone cannot establish this file's age/origin")
        XCTAssertTrue(try XCTUnwrap(relaunched.backupVerificationMessage).contains("age and origin are unknown"))
    }

    func testVerificationComparesPartnerPerspectiveProfileAndSampleFlag() async throws {
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(store.submitPartnerCheckIn(energy: 2, connection: 4, note: "Fictional response", intention: "Listen"))
        let document = try XCTUnwrap(store.prepareBackupFile())
        let original = try XCTUnwrap(JSONSerialization.jsonObject(with: document.data) as? [String: Any])
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        var profile = original
        var partner = try XCTUnwrap(profile["partner"] as? [String: Any])
        partner["name"] = "Different fictional person"
        profile["partner"] = partner
        var sample = original
        sample["containsSampleData"] = false
        var perspective = original
        var history = try XCTUnwrap(perspective["history"] as? [[String: Any]])
        let index = try XCTUnwrap(history.firstIndex { $0["partnerResponse"] is [String: Any] })
        var response = try XCTUnwrap(history[index]["partnerResponse"] as? [String: Any])
        response["note"] = "Different fictional perspective"
        history[index]["partnerResponse"] = response
        perspective["history"] = history
        let before = defaults.dictionaryRepresentation() as NSDictionary
        for json in [profile, sample, perspective] {
            try JSONSerialization.data(withJSONObject: json).write(to: url, options: .atomic)
            let result = await store.verifyBackupFile(at: url)
            XCTAssertEqual(result, .mismatches)
        }
        XCTAssertEqual(defaults.dictionaryRepresentation() as NSDictionary, before)
    }

    func testBackupFileRoundTripPreservesBothResponsesWithoutExtraMetadata() throws {
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(store.submitPartnerCheckIn(energy: 2, connection: 4, note: "Fictional file response", intention: "Listen"))
        let document = try XCTUnwrap(store.prepareBackupFile())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        try document.data.write(to: url, options: .atomic)
        let text = try HeartSyncBackupDocument.readContents(from: url)
        XCTAssertTrue(store.canReviewBackupText(text))
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
        XCTAssertNil(payload["sourceState"], "The in-memory receipt must not leak into the backup format")
        XCTAssertTrue(store.clearAllHistory())
        XCTAssertTrue(store.restoreFromBackupText(text).isSuccess)
        XCTAssertEqual(store.todayCheckIn?.partnerResponse?.note, "Fictional file response")
    }

    func testFileExportOnlyMarksMatchingSavedSnapshotCurrent() throws {
        defaults.removeObject(forKey: "heartsync.backup.lastExportedAt")
        let store = HeartSyncStore(defaults: defaults)
        let earlier = try XCTUnwrap(store.prepareBackupFile())
        XCTAssertFalse(store.hasCurrentBackupExport, "Preparing a document is not saving it")
        store.todayNote = "A later edit while the save panel is open"
        XCTAssertFalse(store.completeBackupFileExport(earlier))
        XCTAssertFalse(store.hasCurrentBackupExport)
        let latest = try XCTUnwrap(store.prepareBackupFile())
        XCTAssertTrue(store.completeBackupFileExport(latest))
        XCTAssertTrue(store.hasCurrentBackupExport)
        let imported = HeartSyncBackupDocument(data: latest.data)
        XCTAssertFalse(store.completeBackupFileExport(imported), "An imported document is not an export receipt")
        defaults.set(Data("Unreadable fixture".utf8), forKey: "heartsync.state.v1")
        let recovery = HeartSyncStore(defaults: defaults)
        XCTAssertNil(recovery.prepareBackupFile())
        XCTAssertFalse(recovery.completeBackupFileExport(latest))
    }

    func testBackupFileReaderRejectsOversizedEmptyBinaryAndFolderInput() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("input.json")
        XCTAssertThrowsError(try HeartSyncBackupDocument.readContents(from: folder))
        for bytes in [Data(), Data([0xff, 0xfe]), Data(repeating: 0x61, count: HeartSyncBackupDocument.maximumByteCount + 1)] {
            try bytes.write(to: file, options: .atomic)
            XCTAssertThrowsError(try HeartSyncBackupDocument.readContents(from: file))
        }
        let validTextButWrongSchema = Data("{\"example\":true}".utf8)
        try validTextButWrongSchema.write(to: file, options: .atomic)
        let store = HeartSyncStore(defaults: defaults)
        let history = store.history
        let text = try HeartSyncBackupDocument.readContents(from: file)
        XCTAssertFalse(store.canReviewBackupText(text))
        XCTAssertEqual(store.history, history, "Reviewing an invalid file must not restore anything")
    }

    func testBundledBrandAssetsAndLaunchMetadataArePresent() throws {
        XCTAssertNotNil(UIImage(named: "HeartSyncBrandMark"))
        XCTAssertNotNil(UIColor(named: "HeartSyncLaunchBackground"))
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "HeartSync")
        let launch = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        XCTAssertEqual(launch["UIColorName"] as? String, "HeartSyncLaunchBackground")
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            let value = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: key) as? String)
            XCTAssertNotNil(value.range(of: #"^\d+(\.\d+){0,2}$"#, options: .regularExpression), key)
        }
    }

    func testRecoveryRejectsUnavailableMutationsWithoutReplacingUnreadableData() throws {
        let corrupt = Data("Unreadable QA fixture".utf8)
        defaults.set(corrupt, forKey: "heartsync.state.v1")
        let store = HeartSyncStore(defaults: defaults)
        let name = store.partner.name
        let draft = store.todayIntention
        XCTAssertFalse(store.applyPreset(try XCTUnwrap(HeartSyncStore.demoPresets.first)))
        XCTAssertFalse(store.resetDemoData())
        XCTAssertFalse(store.clearAllHistory())
        XCTAssertFalse(store.clearDraft())
        XCTAssertEqual(store.partner.name, name)
        XCTAssertEqual(store.todayIntention, draft)
        XCTAssertEqual(defaults.data(forKey: "heartsync.state.v1"), corrupt)
        XCTAssertNotNil(store.recoveryMessage)
    }

    func testClearHistoryRejectsAnInvalidDraftWithoutPretendingItPersisted() {
        let store = HeartSyncStore(defaults: defaults)
        let history = store.history
        store.todayEnergy = .nan
        XCTAssertFalse(store.clearAllHistory())
        XCTAssertEqual(store.history, history)
        XCTAssertEqual(HeartSyncStore(defaults: defaults).history, history)
    }

    func testProfileValidationReportsFailureAndKeepsPersistedData() {
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(store.updatePartner(name: "  Taylor  ", milestone: "  Our week  ", supportFocus: "  Listen  "))
        XCTAssertEqual(HeartSyncStore(defaults: defaults).partner.name, "Taylor")
        XCTAssertEqual(store.partner.milestone, "Our week")
        XCTAssertFalse(store.updatePartner(name: "   ", milestone: "", supportFocus: ""))
        XCTAssertFalse(store.updatePartner(name: String(repeating: "x", count: 201), milestone: "", supportFocus: ""))
        XCTAssertEqual(store.partner.name, "Taylor")
        store.todayEnergy = .nan
        XCTAssertFalse(store.updatePartner(name: "Not persisted", milestone: "", supportFocus: ""))
        XCTAssertEqual(store.partner.name, "Taylor")
        XCTAssertEqual(HeartSyncStore(defaults: defaults).partner.name, "Taylor")
    }

    func testUnreadableStateCannotBePresentedAsABackupOrUpdatedProfile() {
        defaults.removeObject(forKey: "heartsync.backup.lastExportedAt")
        defaults.set(Data("corrupt".utf8), forKey: "heartsync.state.v1")
        let store = HeartSyncStore(defaults: defaults)
        let originalName = store.partner.name
        XCTAssertFalse(store.copyBackupExportToClipboard())
        XCTAssertFalse(store.hasCurrentBackupExport)
        XCTAssertFalse(store.exportStatus.isCurrent)
        XCTAssertTrue(store.exportStatus.title.contains("Recover"))
        XCTAssertFalse(store.updatePartner(name: "Do not claim saved", milestone: "", supportFocus: ""))
        XCTAssertEqual(store.partner.name, originalName)
    }

    func testWeeklySnapshotDoesNotIncludeOldOrFutureCheckIns() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func entry(_ offset: Int, _ rating: Int) throws -> DailyCheckIn {
            DailyCheckIn(date: try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: today)), energy: rating, connection: rating, note: "", intention: "")
        }
        defaults.removeObject(forKey: "heartsync.state.v1")
        defaults.set(try JSONEncoder.iso8601.encode([entry(-8, 1), entry(1, 1), entry(0, 5)]), forKey: "heartsync.history")
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertEqual(store.snapshot.weeklyAverageEnergy, 5)
        XCTAssertEqual(store.snapshot.weeklyAverageConnection, 5)
        defaults.removeObject(forKey: "heartsync.state.v1")
        defaults.set(try JSONEncoder.iso8601.encode([entry(-8, 1)]), forKey: "heartsync.history")
        let oldOnly = HeartSyncStore(defaults: defaults)
        XCTAssertTrue(oldOnly.weeklyStory.contains("No check-ins were recorded"))
        XCTAssertTrue(oldOnly.weeklySummaryText.contains("not recorded"))
    }

    func testRecommendedRitualSymbolsExistForEachRatingBranch() {
        let store = HeartSyncStore(defaults: defaults)
        store.clearAllHistory()
        func assertSymbols() {
            for ritual in store.recommendedRituals {
                XCTAssertNotNil(UIImage(systemName: ritual.symbol), ritual.symbol)
            }
        }
        assertSymbols()
        for (energy, connection) in [(1.0, 5.0), (5.0, 1.0), (5.0, 5.0)] {
            store.todayEnergy = energy
            store.todayConnection = connection
            XCTAssertTrue(store.submitCheckIn())
            assertSymbols()
        }
    }

    func testHomeOverviewChoosesTheNextActionFromBothPerspectives() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        var entry = DailyCheckIn(date: now, energy: 3, connection: 4, note: "", intention: "")
        XCTAssertEqual(HomeOverview(history: [], needsRecovery: false, now: now, calendar: calendar).phase, .notStarted)
        XCTAssertEqual(HomeOverview(history: [entry], needsRecovery: false, now: now, calendar: calendar).phase, .waitingForPartner)
        entry.partnerResponse = PartnerCheckIn(energy: 3, connection: 3, note: "", intention: "")
        let shared = HomeOverview(history: [entry], needsRecovery: false, now: now, calendar: calendar)
        XCTAssertEqual(shared.phase, .together)
        XCTAssertEqual(shared.daysTogether, 1)
        XCTAssertEqual(HomeOverview(history: [entry], needsRecovery: true, now: now, calendar: calendar).phase, .recovery)
    }

    func testHomeWeekExcludesOldAndFutureEntriesAndNeverAssumesAnEmptyScore() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = calendar.startOfDay(for: now)
        func entry(_ offset: Int, _ connection: Int) throws -> DailyCheckIn {
            DailyCheckIn(date: try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: today)), energy: 3, connection: connection, note: "", intention: "")
        }
        let overview = HomeOverview(history: try [entry(-6, 2), entry(0, 5), entry(-7, 1), entry(1, 1)], needsRecovery: false, now: now, calendar: calendar)
        XCTAssertEqual(overview.days.count, 7)
        XCTAssertEqual(overview.daysCheckedIn, 2)
        XCTAssertEqual(try XCTUnwrap(overview.averageConnection), 3.5)
        let empty = HomeOverview(history: [], needsRecovery: false, now: now, calendar: calendar)
        XCTAssertNil(empty.averageConnection)
        XCTAssertEqual(empty.daysCheckedIn, 0)
    }

    func testHomeWeekUsesCalendarDaysAcrossDaylightSavingAndChangesAtMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Halifax"))
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-11-02T04:30:00Z"))
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: now))
        let entry = DailyCheckIn(date: yesterday, energy: 3, connection: 4, note: "", intention: "")
        let overview = HomeOverview(history: [entry], needsRecovery: false, now: now, calendar: calendar)
        XCTAssertEqual(Set(overview.days.map(\.date)).count, 7)
        XCTAssertEqual(overview.phase, .notStarted)
        XCTAssertEqual(overview.daysCheckedIn, 1)
    }

    func testCleanInstallIsEmptyUntilSamplesAreExplicitlyRequested() {
        defaults.removePersistentDomain(forName: suiteName)
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertFalse(store.hasHistory)
        XCTAssertFalse(store.containsSampleData)
        XCTAssertEqual(store.partner.name, "Your partner")
        store.resetDemoData()
        XCTAssertTrue(store.hasHistory)
        XCTAssertTrue(HeartSyncStore(defaults: defaults).containsSampleData)
        store.clearAllHistory()
        XCTAssertFalse(HeartSyncStore(defaults: defaults).hasHistory)
        XCTAssertFalse(store.containsSampleData)
    }

    func testDraftAutosavesWithoutAViewAndReloadsBothResponses() {
        let store = HeartSyncStore(defaults: defaults)
        store.todayNote = "A draft survives app termination"
        store.todayEnergy = 2
        let reloaded = HeartSyncStore(defaults: defaults)
        XCTAssertEqual(reloaded.todayNote, "A draft survives app termination")
        XCTAssertEqual(reloaded.todayEnergy, 2)
        XCTAssertNil(reloaded.recoveryMessage)
    }

    func testCorruptVersionedStateIsPreservedUntilRecoveryIsChosen() {
        let corrupt = Data("unreadable".utf8)
        defaults.set(corrupt, forKey: "heartsync.state.v1")
        let store = HeartSyncStore(defaults: defaults)
        XCTAssertNotNil(store.recoveryMessage)
        XCTAssertFalse(store.hasHistory)
        store.todayNote = "Do not overwrite corrupted data"
        store.resetDemoData()
        XCTAssertEqual(defaults.data(forKey: "heartsync.state.v1"), corrupt)
        store.startFreshAfterRecovery()
        XCTAssertNil(store.recoveryMessage)
        XCTAssertEqual(defaults.data(forKey: "heartsync.recovery.unreadable"), corrupt)
        XCTAssertFalse(HeartSyncStore(defaults: defaults).hasHistory)
    }

    func testInvalidBackupIsRejectedWithoutPartialReplacement() throws {
        let store = HeartSyncStore(defaults: defaults)
        let original = store.history
        let originalPartner = store.partner.name
        let json = try XCTUnwrap(store.backupExportText.data(using: .utf8))
        var payload = try XCTUnwrap(JSONSerialization.jsonObject(with: json) as? [String: Any])
        payload["partner"] = ["name": "Must not apply", "milestone": "", "supportFocus": ""]
        payload["draftEnergy"] = 999
        let bad = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        XCTAssertFalse(store.restoreFromBackupText(bad).isSuccess)
        XCTAssertEqual(store.history, original)
        XCTAssertEqual(store.partner.name, originalPartner)
        payload["draftEnergy"] = 3
        payload["schemaVersion"] = 99
        let future = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
        XCTAssertFalse(store.restoreFromBackupText(future).isSuccess)
    }

    func testDuplicateHistoryAndPartnerRatingsAreRejected() throws {
        let store = HeartSyncStore(defaults: defaults)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var payload = try decoder.decode(HeartSyncBackupExport.self, from: Data(store.backupExportText.utf8))
        let first = try XCTUnwrap(payload.history.first)
        payload = HeartSyncBackupExport(exportedAt: payload.exportedAt, partner: payload.partner,
            history: [first, first], draftEnergy: 3, draftConnection: 3, draftNote: "", draftIntention: "")
        let encoder = JSONEncoder.iso8601
        XCTAssertFalse(store.restoreFromBackupText(String(decoding: try encoder.encode(payload), as: UTF8.self)).isSuccess)
        var entry = first
        entry.partnerResponse = PartnerCheckIn(energy: -1, connection: 3, note: "", intention: "")
        XCTAssertFalse(HeartSyncValidation.history([entry]))
    }

    func testPartnerCheckInPersistsAndSurvivesEditingFirstResponse() {
        let store = HeartSyncStore(defaults: defaults)
        store.clearAllHistory()
        XCTAssertFalse(store.submitPartnerCheckIn(energy: 3, connection: 3, note: "", intention: ""))
        store.todayNote = "First perspective"
        store.submitCheckIn()
        XCTAssertFalse(store.submitPartnerCheckIn(energy: 0, connection: 3, note: "", intention: ""))
        XCTAssertTrue(store.submitPartnerCheckIn(energy: 2, connection: 4, note: "  Partner perspective  ", intention: "  Take a walk  "))
        XCTAssertEqual(store.todayCheckIn?.note, "First perspective")
        XCTAssertEqual(store.todayCheckIn?.partnerResponse?.note, "Partner perspective")
        let loaded = HeartSyncStore(defaults: defaults)
        XCTAssertEqual(loaded.todayCheckIn?.partnerResponse?.intention, "Take a walk")
        loaded.todayNote = "Edited first perspective"
        loaded.submitCheckIn()
        XCTAssertEqual(loaded.todayCheckIn?.partnerResponse?.connection, 4)
        XCTAssertEqual(loaded.history.count, 1)
        let backup = loaded.backupExportText
        loaded.clearAllHistory()
        XCTAssertTrue(loaded.restoreFromBackupText(backup).isSuccess)
        XCTAssertEqual(loaded.todayCheckIn?.partnerResponse?.energy, 2)
    }

    func testLegacyCheckInDecodesWithoutPartnerResponse() throws {
        let legacy = """
        {"id":"EE0F3625-F325-4B1A-81CF-47D6EAD70AB3","date":0,"energy":3,"connection":4,"note":"Legacy","intention":"Listen"}
        """
        let entry = try JSONDecoder().decode(DailyCheckIn.self, from: Data(legacy.utf8))
        XCTAssertNil(entry.partnerResponse)
        XCTAssertNil(CoupleDailySummary(entry: entry))
    }

    func testCoupleSummaryRespondsToLowEnergyAndDifferentPerspectives() throws {
        var entry = DailyCheckIn(date: .now, energy: 4, connection: 5, note: "", intention: "")
        entry.partnerResponse = PartnerCheckIn(energy: 4, connection: 2, note: "", intention: "")
        let summary = try XCTUnwrap(CoupleDailySummary(entry: entry))
        XCTAssertEqual(summary.connectionGap, 3)
        XCTAssertEqual(summary.averageConnection, 3.5)
        XCTAssertTrue(summary.conversationPrompt.contains("differently"))
        entry.partnerResponse?.energy = 1
        XCTAssertTrue(try XCTUnwrap(CoupleDailySummary(entry: entry)).conversationPrompt.contains("running low"))
        entry.partnerResponse?.energy = 5
        entry.partnerResponse?.connection = 5
        XCTAssertTrue(try XCTUnwrap(CoupleDailySummary(entry: entry)).conversationPrompt.contains("appreciated"))
    }

    func testPreviewStoresKeepEditsAndEmptyHistoryIsolated() {
        let first = HeartSyncStore.makePreview(defaults: defaults)
        first.clearAllHistory()
        first.updatePartner(name: "Preview edit", milestone: "Preview", supportFocus: "Preview")

        let secondDefaults = HeartSyncStore.makePreviewDefaults()
        let emptyDefaults = HeartSyncStore.makePreviewDefaults()
        defer {
            // Remove any persisted preview edits from this test's temporary suites.
            for previewDefaults in [secondDefaults, emptyDefaults] {
                for key in previewDefaults.dictionaryRepresentation().keys where key.hasPrefix("heartsync.") {
                    previewDefaults.removeObject(forKey: key)
                }
            }
        }
        let second = HeartSyncStore.makePreview(defaults: secondDefaults)
        XCTAssertTrue(second.hasHistory)
        XCTAssertEqual(second.partner.name, HeartSyncSampleData.partner.name)
        XCTAssertEqual(secondDefaults.bool(forKey: "heartsync.shouldShowOnboarding"), false)
        XCTAssertTrue(secondDefaults.bool(forKey: "heartsync.hasAcknowledgedEmptyHistory"))

        let empty = HeartSyncStore.makePreview(defaults: emptyDefaults, emptyHistory: true)
        XCTAssertFalse(empty.hasHistory)
        XCTAssertTrue(second.hasHistory)
        XCTAssertEqual(first.partner.name, "Preview edit")
    }

    func testSubmitCheckInPersistsTrimmedEntryAndRetainsDraftForSafeEditing() {
        let store = HeartSyncStore(defaults: defaults)

        store.todayEnergy = 2
        store.todayConnection = 4
        store.todayNote = "  Needed a calmer conversation tonight.  "
        store.todayIntention = "  Protect 15 minutes after dinner.  "

        store.submitCheckIn()

        guard let todayCheckIn = store.todayCheckIn else {
            return XCTFail("Expected a saved check-in for today.")
        }

        XCTAssertEqual(todayCheckIn.energy, 2)
        XCTAssertEqual(todayCheckIn.connection, 4)
        XCTAssertEqual(todayCheckIn.note, "Needed a calmer conversation tonight.")
        XCTAssertEqual(todayCheckIn.intention, "Protect 15 minutes after dinner.")
        XCTAssertEqual(store.todayNote, "  Needed a calmer conversation tonight.  ")
        XCTAssertEqual(store.todayIntention, "  Protect 15 minutes after dinner.  ")
        XCTAssertTrue(store.submitCheckIn())
        XCTAssertEqual(store.todayCheckIn?.note, "Needed a calmer conversation tonight.")

        let reloadedStore = HeartSyncStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.todayCheckIn?.note, "Needed a calmer conversation tonight.")
        XCTAssertEqual(reloadedStore.todayCheckIn?.intention, "Protect 15 minutes after dinner.")
    }

    func testSnapshotStreakCountsOnlyConsecutiveDaysIncludingToday() throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        let history = [
            DailyCheckIn(date: today, energy: 4, connection: 4, note: "Today", intention: "Keep it steady"),
            DailyCheckIn(date: try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: today)), energy: 3, connection: 4, note: "Yesterday", intention: "Check in earlier"),
            DailyCheckIn(date: try XCTUnwrap(calendar.date(byAdding: .day, value: -2, to: today)), energy: 5, connection: 5, note: "Two days ago", intention: "Protect dinner"),
            DailyCheckIn(date: try XCTUnwrap(calendar.date(byAdding: .day, value: -4, to: today)), energy: 2, connection: 3, note: "Gap day", intention: "Try again tomorrow"),
        ]

        let data = try JSONEncoder.iso8601.encode(history)
        defaults.removeObject(forKey: "heartsync.state.v1")
        defaults.set(data, forKey: "heartsync.history")

        let reloadedStore = HeartSyncStore(defaults: defaults)
        XCTAssertEqual(reloadedStore.snapshot.streakDays, 3)
    }

    func testBackupExportFreshnessChangesAfterExportAndLaterEdit() {
        let store = HeartSyncStore(defaults: defaults)

        XCTAssertFalse(store.hasCurrentBackupExport)
        XCTAssertEqual(store.exportStatus.title, "Backup export recommended")

        store.copyBackupExportToClipboard()

        XCTAssertTrue(store.hasCurrentBackupExport)
        XCTAssertEqual(store.exportStatus.title, "Backup export is current")

        store.todayNote = "A new local draft change"
        store.saveDraft()

        XCTAssertFalse(store.hasCurrentBackupExport)
        XCTAssertEqual(store.exportStatus.title, "Backup export needs refresh")
    }

    func testRestoreFromBackupTextReplacesProfileHistoryAndDraft() {
        let sourceStore = HeartSyncStore(defaults: defaults)
        sourceStore.updatePartner(name: "Taylor", milestone: "Rebuild week", supportFocus: "More honest repair conversations")
        sourceStore.todayEnergy = 5
        sourceStore.todayConnection = 2
        sourceStore.todayNote = "Draft note to restore"
        sourceStore.todayIntention = "Draft intention to restore"
        sourceStore.submitCheckIn()

        let backupText = sourceStore.backupExportText

        let restoreSuiteName = "HeartSyncStoreRestoreTests-\(UUID().uuidString)"
        let otherDefaults = UserDefaults(suiteName: restoreSuiteName)!
        otherDefaults.removePersistentDomain(forName: restoreSuiteName)
        let restoredStore = HeartSyncStore(defaults: otherDefaults)

        let result = restoredStore.restoreFromBackupText(backupText)

        XCTAssertTrue(result.isSuccess)
        XCTAssertEqual(result.title, "Backup restored")
        XCTAssertEqual(restoredStore.partner.name, "Taylor")
        XCTAssertEqual(restoredStore.partner.milestone, "Rebuild week")
        XCTAssertEqual(restoredStore.partner.supportFocus, "More honest repair conversations")
        XCTAssertEqual(restoredStore.todayEnergy, sourceStore.todayEnergy)
        XCTAssertEqual(restoredStore.todayConnection, sourceStore.todayConnection)
        XCTAssertEqual(restoredStore.history.count, sourceStore.history.count)
        XCTAssertEqual(restoredStore.todayCheckIn?.note, sourceStore.todayCheckIn?.note)
        XCTAssertTrue(restoredStore.hasCurrentBackupExport)

        otherDefaults.removePersistentDomain(forName: restoreSuiteName)
    }

    func testRestoreFromInvalidBackupTextFailsWithoutChangingState() {
        let store = HeartSyncStore(defaults: defaults)
        let originalPartnerName = store.partner.name
        let originalHistoryCount = store.history.count

        let result = store.restoreFromBackupText("not valid backup json")

        XCTAssertFalse(result.isSuccess)
        XCTAssertEqual(result.title, "Backup could not be restored")
        XCTAssertEqual(store.partner.name, originalPartnerName)
        XCTAssertEqual(store.history.count, originalHistoryCount)
    }

    func testClearAllHistoryMakesBackupOptionalAndHistoryEmpty() {
        let store = HeartSyncStore(defaults: defaults)

        XCTAssertTrue(store.hasHistory)

        store.clearAllHistory()

        XCTAssertFalse(store.hasHistory)
        XCTAssertEqual(store.exportStatus.title, "Backup export is optional right now")

        let reloadedStore = HeartSyncStore(defaults: defaults)
        XCTAssertFalse(reloadedStore.hasHistory)
        XCTAssertEqual(reloadedStore.history.count, 0)
    }
}

private extension JSONEncoder {
    static var iso8601: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}
