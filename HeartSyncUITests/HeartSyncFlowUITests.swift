import XCTest

final class HeartSyncFlowUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(samples: Bool = false, largeType: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "--skip-onboarding"]
        if samples { app.launchArguments.append("--samples") }
        if largeType { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] }
        app.launch()
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<16 {
            if element.exists && element.isHittable { return }
            let exists = element.exists
            let frame = exists ? element.frame : .zero
            // iPad presents flows in centred sheets. Scope to the target's
            // scroll view or Form collection, never the background content.
            let identifier = exists ? element.identifier : ""
            let scroll = identifier.isEmpty ? nil : app.descendants(matching: .scrollView)
                .containing(element.elementType, identifier: identifier).firstMatch
            let form = identifier.isEmpty ? nil : app.descendants(matching: .collectionView)
                .containing(element.elementType, identifier: identifier).firstMatch
            // A lazy offscreen row has no resolvable identifier yet. Prefer a
            // substantial centred modal viewport over the background app view.
            let candidates = app.descendants(matching: .scrollView).allElementsBoundByIndex +
                app.descendants(matching: .collectionView).allElementsBoundByIndex
            let fallback = candidates.filter {
                $0.exists && $0.frame.height >= app.frame.height * 0.25 &&
                    $0.frame.width > 0 && app.frame.intersects($0.frame)
            }.map { $0.frame }.min { $0.width * $0.height < $1.width * $1.height } ?? app.frame
            let viewport = scroll?.exists == true ? scroll!.frame :
                (form?.exists == true ? form!.frame : fallback)
            let moveUp = !exists || frame.height == 0 || frame.midY > viewport.midY
            // Keep drags in the viewport margin, away from fields and sliders.
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let x = viewport.minX + min(12, viewport.width * 0.03)
            let start = origin.withOffset(CGVector(dx: x, dy: viewport.minY + viewport.height * (moveUp ? 0.75 : 0.30)))
            let end = origin.withOffset(CGVector(dx: x, dy: viewport.minY + viewport.height * (moveUp ? 0.30 : 0.75)))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTFail("Element should be reachable by scrolling: \(element). Hierarchy: \(app.debugDescription)")
    }

    private func confirmAlert(_ title: String, action: String, in app: XCUIApplication) {
        let alert = app.alerts[title]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        // Newer SwiftUI may expose both the labelled wrapper and its nested button.
        let button = alert.buttons.matching(identifier: action).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    private func seekProfile(_ element: XCUIElement, in app: XCUIApplication, upward: Bool) {
        for _ in 0..<14 {
            // Hittable can be true for a clipped row under navigation/tab chrome.
            // Require the whole control to be inside the form before tapping it.
            let top = app.navigationBars.firstMatch.frame.maxY + 8
            let bottom = app.tabBars.firstMatch.frame.minY - 8
            let exists = element.exists
            let frame = exists ? element.frame : .zero
            if exists && element.isHittable && frame.height > 0 &&
                frame.minY >= top && frame.maxY <= bottom { return }
            let moveUp = exists && frame.height > 0 ? frame.maxY > bottom : upward
            // Drag in the form's margin so a nested JSON editor cannot consume the scroll.
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: moveUp ? 0.75 : 0.30))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: moveUp ? 0.30 : 0.75))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTFail("Profile control must be fully visible and reachable: \(element)")
    }

    private func assertWithinScreenWidth(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertGreaterThanOrEqual(element.frame.minX, app.frame.minX, "Leading edge must not be clipped")
        XCTAssertLessThanOrEqual(element.frame.maxX, app.frame.maxX, "Trailing edge must not be clipped")
    }

    private func screenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchBackupFiles() -> (XCUIApplication, String) {
        let app = XCUIApplication()
        let token = UUID().uuidString
        app.launchArguments = ["--ui-testing", "--reset", "--skip-onboarding", "--samples", "--paired-samples"]
        app.launchEnvironment["HEARTSYNC_UI_BACKUP_FIXTURE_ID"] = token
        app.launch()
        XCTAssertTrue(app.buttons["home.primaryAction"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Profile"].tap()
        return (app, token)
    }

    private func tapVisibleNativeLabel(_ label: String, in app: XCUIApplication) -> Bool {
        let candidates = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@", label, label))
        if let element = candidates.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
            element.tap()
            return true
        }
        return false
    }

    private func nativePickerCancel(in app: XCUIApplication) -> XCUIElement {
        // iOS 26 can expose the same native toolbar action as Button or Other.
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Cancel")).firstMatch
    }

    private func nativePickerIsPresented(in app: XCUIApplication) -> Bool {
        nativePickerCancel(in: app).exists ||
            app.otherElements["Browse View (Picker)"].firstMatch.exists ||
            app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].exists
    }

    private func cancelNativePicker(in app: XCUIApplication) {
        XCTAssertTrue(nativePickerCancel(in: app).waitForExistence(timeout: 30),
                      "A native picker must appear before cancellation")
        // The toolbar's accessibility role is not a reliable interaction signal:
        // both Button and Other have produced invalid (-1, -1) hit points in CI.
        // Use actual native sheet gestures, then observe dismissal before retrying.
        for attempt in 1...3 {
            let cancel = nativePickerCancel(in: app)
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                cancel.exists && cancel.frame.width > 0 && cancel.frame.height > 0
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
            let frame = cancel.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            // Cancel's observed toolbar frame anchors the sheet's top edge.
            let start = origin.withOffset(CGVector(dx: app.frame.midX, dy: max(app.frame.minY + 4, frame.minY - 16)))
            let end = origin.withOffset(CGVector(dx: app.frame.midX, dy: app.frame.maxY - 20))
            start.press(forDuration: 0.1, thenDragTo: end)
            let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                !self.nativePickerIsPresented(in: app) && app.navigationBars["Profile"].exists
            }, object: nil)
            if XCTWaiter.wait(for: [dismissed], timeout: 10) == .completed { return }
            screenshot(app, name: "Native-picker-dismissal-attempt-\(attempt)")
            // Some open presentations are full screen: activate the observed Cancel
            // frame directly, avoiding XCTest's invalid accessibility hit point.
            if cancel.exists {
                let bounds = cancel.frame
                XCTAssertTrue(app.frame.contains(bounds), "Cancel must be on screen")
                origin.withOffset(CGVector(dx: bounds.midX, dy: bounds.midY)).tap()
                let closed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    !self.nativePickerIsPresented(in: app) && app.navigationBars["Profile"].exists
                }, object: nil)
                if XCTWaiter.wait(for: [closed], timeout: 10) == .completed { return }
            }
        }
        XCTFail("Native picker must actually dismiss after bounded cancellation gestures: \(app.debugDescription)")
    }

    private func localDocuments(in app: XCUIApplication) {
        XCTAssertTrue(nativePickerCancel(in: app).waitForExistence(timeout: 10), "Native document picker must open")
        for _ in 0..<6 {
            if tapVisibleNativeLabel("HeartSync", in: app) { return }
            if tapVisibleNativeLabel("On My iPhone", in: app) { continue }
            if tapVisibleNativeLabel("Browse", in: app) { continue }
            if tapVisibleNativeLabel("Locations", in: app) { continue }
        }
        XCTFail("Cannot reach local HeartSync Documents through the native picker: \(app.debugDescription)")
    }

    private func selectNativeBackup(_ stem: String, excluding excluded: String = "", in app: XCUIApplication) {
        localDocuments(in: app)
        let predicate = excluded.isEmpty ? NSPredicate(format: "label BEGINSWITH %@", stem) :
            NSPredicate(format: "label BEGINSWITH %@ AND NOT label BEGINSWITH %@", stem, excluded)
        let entries = app.descendants(matching: .any).matching(predicate)
        // File Provider enumeration continues after folder navigation finishes.
        // Wait for the actual selectable item rather than taking one early snapshot.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            entries.allElementsBoundByIndex.contains(where: { $0.exists && $0.isHittable })
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed,
                       "Native file must become selectable: \(stem)")
        guard let entry = entries.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) else {
            XCTFail("Native picker did not expose \(stem): \(app.debugDescription)")
            return
        }
        entry.tap()
        let open = app.buttons["Open"].firstMatch
        if open.waitForExistence(timeout: 2), open.isHittable { open.tap() }
    }

    private func waitLabel(_ element: XCUIElement, contains text: String, in app: XCUIApplication) {
        reveal(element, in: app)
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            element.exists && element.label.contains(text)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 15), .completed)
    }

    private func tapProfile(_ identifier: String, in app: XCUIApplication, upward: Bool = true) {
        let control = app.buttons[identifier]
        seekProfile(control, in: app, upward: upward)
        control.tap()
    }

    func testNativeBackupPickerCancellationAndReadOnlyVerification() {
        let (app, token) = launchBackupFiles()
        tapProfile("backup.importFile", in: app)
        cancelNativePicker(in: app)
        tapProfile("backup.verifyFile", in: app)
        cancelNativePicker(in: app)
        XCTAssertFalse(app.staticTexts["backup.verificationStatus"].exists)
        let safety = app.descendants(matching: .any).matching(identifier: "backup.safety").firstMatch
        seekProfile(safety, in: app, upward: false)
        XCTAssertTrue((safety.value as? String ?? "").contains("No JSON backup exported yet"))

        tapProfile("backup.verifyFile", in: app)
        let stem = "HeartSync-QA-" + token
        selectNativeBackup(stem, excluding: stem + "-invalid", in: app)
        let result = app.staticTexts["backup.verificationStatus"]
        waitLabel(result, contains: "Backup matches local data", in: app)
        tapProfile("backup.verifyFile", in: app, upward: false)
        selectNativeBackup(stem + "-invalid", in: app)
        waitLabel(result, contains: "Could not verify", in: app)
        let input = app.textViews["backup.input"]
        reveal(input, in: app)
        XCTAssertEqual(input.value as? String ?? "", "", "Verification must not populate the restore preview")
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("View your shared check-in"))
    }

    func testNativeBackupFileSaveReopenReviewAndExplicitRestore() {
        let (app, token) = launchBackupFiles()
        tapProfile("backup.exportFile", in: app)
        cancelNativePicker(in: app)
        let safety = app.descendants(matching: .any).matching(identifier: "backup.safety").firstMatch
        seekProfile(safety, in: app, upward: false)
        XCTAssertTrue((safety.value as? String ?? "").contains("No JSON backup exported yet"), "Cancelled save cannot mark a backup exported")
        tapProfile("backup.exportFile", in: app)
        localDocuments(in: app)
        let save = ["Export", "Save", "Move"].compactMap { name -> XCUIElement? in
            let button = app.buttons[name].firstMatch
            return button.exists && button.isHittable ? button : nil
        }.first
        XCTAssertNotNil(save, "Native save action must be visible: \(app.debugDescription)")
        save?.tap()
        waitLabel(app.staticTexts["backup.fileStatus"], contains: "Backup file saved", in: app)
        screenshot(app, name: "Native-local-backup-save-feedback")

        tapProfile("data.clearHistory", in: app)
        confirmAlert("Clear all saved moments?", action: "history.confirmClear", in: app)
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 10))
        app.buttons["Not now"].tap()
        tapProfile("backup.verifyFile", in: app, upward: false)
        let exported = "HeartSync-QA-export-" + token
        selectNativeBackup(exported, in: app)
        waitLabel(app.staticTexts["backup.verificationStatus"], contains: "Backup is stale", in: app)
        tapProfile("backup.importFile", in: app, upward: false)
        selectNativeBackup(exported, in: app)
        waitLabel(app.staticTexts["backup.fileStatus"], contains: "File loaded for review", in: app)
        screenshot(app, name: "Native-file-preview-before-explicit-restore")
        let input = app.textViews["backup.input"]
        reveal(input, in: app)
        XCTAssertTrue((input.value as? String ?? "").contains("Fictional partner perspective"))
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("Start today’s check-in"), "Opening/reviewing/verifying a file must not restore history")
        app.tabBars.buttons["Profile"].tap()
        // Profile retains its scroll position near the JSON preview across tabs.
        // The earlier file actions can be outside the lazy form's element tree.
        tapProfile("backup.importFile", in: app, upward: false)
        cancelNativePicker(in: app)
        reveal(input, in: app)
        XCTAssertTrue((input.value as? String ?? "").contains("Fictional partner perspective"), "Cancelling open preserves the reviewed preview")
        tapProfile("backup.restore", in: app)
        confirmAlert("Restore HeartSync backup?", action: "Cancel", in: app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("Start today’s check-in"))
        app.tabBars.buttons["Profile"].tap()
        tapProfile("backup.restore", in: app)
        confirmAlert("Restore HeartSync backup?", action: "backup.confirmRestore", in: app)
        waitLabel(app.staticTexts["backup.restoreStatus"], contains: "Backup restored", in: app)
        app.terminate()
        app.launchArguments = ["--ui-testing", "--skip-onboarding"]
        app.launch()
        XCTAssertTrue(app.buttons["home.primaryAction"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("View your shared check-in"))
    }

    func testCaptureSixScreenFictionalReviewSequence() {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        XCTAssertTrue(app.staticTexts["onboarding.welcomeTitle"].waitForExistence(timeout: 15))
        screenshot(app, name: "Review-01-Welcome-simulator")
        let begin = app.buttons["onboarding.primary"]
        reveal(begin, in: app)
        begin.tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Home")).firstMatch.tap()
        let start = app.buttons["home.primaryAction"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertTrue(start.label.contains("Start today’s check-in"))
        reveal(start, in: app)
        screenshot(app, name: "Review-02-Home-before-check-in-simulator")
        start.tap()
        XCTAssertTrue(app.navigationBars["Check-In"].waitForExistence(timeout: 5))
        screenshot(app, name: "Review-03-Check-In-ratings-simulator")
        let reflection = app.descendants(matching: .any).matching(identifier: "checkIn.note").firstMatch
        reveal(reflection, in: app)
        reflection.tap()
        reflection.typeText("Fictional demo: We took a walk and listened.")
        app.buttons["keyboard.done"].tap()
        app.buttons["checkIn.save"].tap()
        XCTAssertTrue(app.buttons["checkIn.continueTogether"].waitForExistence(timeout: 5))
        app.buttons["checkIn.continueTogether"].tap()
        let savePartner = app.buttons["couple.save"]
        reveal(savePartner, in: app)
        XCTAssertFalse(savePartner.isEnabled)
        let consent = app.switches["couple.consent"]
        reveal(consent, in: app)
        screenshot(app, name: "Review-04-Together-before-consent-simulator")
        consent.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let agreed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: consent)
        XCTAssertEqual(XCTWaiter.wait(for: [agreed], timeout: 5), .completed)
        reveal(savePartner, in: app)
        XCTAssertTrue(savePartner.isEnabled)
        savePartner.tap()
        let summary = app.staticTexts["couple.summary"]
        reveal(summary, in: app)
        screenshot(app, name: "Review-05-Together-conversation-simulator")
        app.navigationBars["Together"].buttons["Done"].tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Moments")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Moments"].waitForExistence(timeout: 5))
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Fictional demo: We took a walk and listened.")).firstMatch
        reveal(saved, in: app)
        XCTAssertTrue(saved.exists)
        screenshot(app, name: "Review-06-Moments-simulator")
    }

    func testCancelClearThenRestorePairedBackupAndRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "--skip-onboarding", "--samples", "--paired-samples"]
        app.launch()
        XCTAssertTrue(app.buttons["home.primaryAction"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("View your shared check-in"))
        app.tabBars.buttons["Profile"].tap()
        let copy = app.buttons["backup.copy"]
        seekProfile(copy, in: app, upward: true)
        copy.tap()
        let copied = app.staticTexts["backup.status"]
        seekProfile(copied, in: app, upward: true)
        XCTAssertTrue(copied.waitForExistence(timeout: 5))
        XCTAssertTrue(copied.label.contains("Backup export copied"), "Confirm copy succeeded before clearing fictional history")
        let clear = app.buttons["data.clearHistory"]
        seekProfile(clear, in: app, upward: true)
        clear.tap()
        confirmAlert("Clear all saved moments?", action: "Cancel", in: app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("View your shared check-in"))

        app.tabBars.buttons["Profile"].tap()
        seekProfile(clear, in: app, upward: true)
        clear.tap()
        confirmAlert("Clear all saved moments?", action: "history.confirmClear", in: app)
        let notNow = app.buttons["Not now"]
        XCTAssertTrue(notNow.waitForExistence(timeout: 10))
        notNow.tap()
        let paste = app.buttons["backup.paste"]
        seekProfile(paste, in: app, upward: false)
        paste.tap()
        let input = app.textViews["backup.input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        XCTAssertTrue(NSPredicate(format: "value BEGINSWITH %@", "{").evaluate(with: input), "Paste must populate the JSON editor before restore")
        let restore = app.buttons["backup.restore"]
        seekProfile(restore, in: app, upward: true)
        let enabled = expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: restore)
        wait(for: [enabled], timeout: 5)
        restore.tap()
        confirmAlert("Restore HeartSync backup?", action: "backup.confirmRestore", in: app)
        let status = app.staticTexts["backup.restoreStatus"]
        seekProfile(status, in: app, upward: true)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertTrue(status.label.contains("Backup restored"))
        screenshot(app, name: "Restore result remains beside backup controls")
        app.terminate()
        app.launchArguments = ["--ui-testing", "--skip-onboarding"]
        app.launch()
        XCTAssertTrue(app.buttons["home.primaryAction"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["home.primaryAction"].label.contains("View your shared check-in"))
        reveal(app.buttons["home.primaryAction"], in: app)
        app.buttons["home.primaryAction"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Fictional partner perspective")).firstMatch.exists)
    }

    func testRecoveryDisablesUnavailableActionsAndExplicitFreshStartPersists() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset", "--skip-onboarding", "--unreadable-state"]
        app.launch()
        let primary = app.buttons["home.primaryAction"]
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        XCTAssertTrue(primary.label.contains("Recover saved data"))
        reveal(primary, in: app)
        primary.tap()
        XCTAssertFalse(app.buttons["profile.save"].isEnabled)
        let reset = app.buttons["data.resetSamples"]
        seekProfile(reset, in: app, upward: true)
        XCTAssertFalse(reset.isEnabled)
        let clear = app.buttons["data.clearHistory"]
        seekProfile(clear, in: app, upward: true)
        XCTAssertFalse(clear.isEnabled)
        XCTAssertFalse(app.buttons["data.clearDraft"].isEnabled)
        let fresh = app.buttons["recovery.startFresh"]
        seekProfile(fresh, in: app, upward: false)
        fresh.tap()
        confirmAlert("Start fresh?", action: "recovery.confirmFresh", in: app)
        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(primary.label.contains("Start today’s check-in"))
        app.terminate()
        app.launchArguments = ["--ui-testing", "--skip-onboarding"]
        app.launch()
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        XCTAssertTrue(primary.label.contains("Start today’s check-in"))
    }

    func testProfileValidationAndRelaunchKeepTheLastSavedName() {
        let app = launch()
        app.tabBars.buttons["Profile"].tap()
        let name = app.textFields["profile.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        let original = name.value as? String ?? ""
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.count) + "Taylor")
        app.buttons["profile.keyboardDone"].tap()
        app.buttons["profile.save"].tap()
        XCTAssertTrue(app.staticTexts["profile.status"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["profile.status"].label, "Profile saved locally.")

        name.tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + String(repeating: "x", count: 201))
        app.buttons["profile.keyboardDone"].tap()
        app.buttons["profile.save"].tap()
        XCTAssertTrue(app.staticTexts["profile.status"].label.contains("Profile was not saved"))
        screenshot(app, name: "Profile validation explains unsaved input")

        app.terminate()
        app.launchArguments = ["--ui-testing", "--skip-onboarding"]
        app.launch()
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Taylor")
        let exportFile = app.buttons["backup.exportFile"]
        seekProfile(exportFile, in: app, upward: true)
        XCTAssertTrue(exportFile.isEnabled)
        let importFile = app.buttons["backup.importFile"]
        seekProfile(importFile, in: app, upward: true)
        XCTAssertTrue(importFile.isEnabled)
        let verifyFile = app.buttons["backup.verifyFile"]
        seekProfile(verifyFile, in: app, upward: true)
        XCTAssertTrue(verifyFile.isEnabled)
        screenshot(app, name: "Backup file actions and readable-JSON disclosure")
    }

    func testFirstLaunchStartsCheckInWithoutAnEmptyHistoryDetour() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset"]
        app.launch()
        let brand = app.staticTexts["brand.name"]
        XCTAssertTrue(brand.waitForExistence(timeout: 15))
        XCTAssertEqual(brand.label, "HeartSync")
        let disclosure = app.staticTexts["brand.privacy"]
        XCTAssertTrue(disclosure.exists)
        XCTAssertTrue(disclosure.label.contains("same device"))
        screenshot(app, name: "Welcome brand and shared-device disclosure")
        let start = app.buttons["onboarding.primary"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        reveal(start, in: app)
        start.tap()
        XCTAssertTrue(app.navigationBars["Check-In"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["checkIn.save"].exists)
        XCTAssertFalse(app.staticTexts["onboarding.recoveryTitle"].exists)
    }

    func testCouplesCheckInConsentSummaryAndRelaunch() {
        let app = launch()
        let start = app.buttons["home.primaryAction"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        reveal(start, in: app)
        start.tap()
        let reflection = app.descendants(matching: .any).matching(identifier: "checkIn.note").firstMatch
        reveal(reflection, in: app)
        reflection.tap()
        reflection.typeText("We made time to listen.")
        app.buttons["keyboard.done"].tap()
        app.buttons["checkIn.save"].tap()
        XCTAssertTrue(app.buttons["checkIn.continueTogether"].waitForExistence(timeout: 5))
        app.buttons["checkIn.continueTogether"].tap()
        let savePartner = app.buttons["couple.save"]
        reveal(savePartner, in: app)
        XCTAssertFalse(savePartner.isEnabled)
        let consent = app.switches["couple.consent"]
        reveal(consent, in: app)
        // SwiftUI exposes the entire labelled row as the switch. Tap its trailing control,
        // not the centre of the long consent label.
        consent.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let agreed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: consent)
        XCTAssertEqual(XCTWaiter.wait(for: [agreed], timeout: 5), .completed)
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: savePartner)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        reveal(savePartner, in: app)
        XCTAssertTrue(savePartner.isEnabled)
        savePartner.tap()
        XCTAssertTrue(app.staticTexts["couple.summary"].waitForExistence(timeout: 5))
        screenshot(app, name: "Both perspectives and conversation prompt")
        app.navigationBars["Together"].buttons["Done"].tap()
        app.terminate()
        app.launchArguments = ["--ui-testing", "--skip-onboarding"]
        app.launch()
        let shared = app.buttons["home.primaryAction"]
        XCTAssertTrue(shared.waitForExistence(timeout: 15))
        XCTAssertTrue(shared.label.contains("View your shared check-in"), "Both saved responses must survive relaunch")
        reveal(shared, in: app)
        shared.tap()
        let persistedReflection = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "We made time to listen.")).firstMatch
        reveal(persistedReflection, in: app)
        XCTAssertTrue(persistedReflection.exists)
        let summary = app.staticTexts["couple.summary"]
        reveal(summary, in: app)
        XCTAssertTrue(summary.exists && summary.isHittable)
    }

    func testEmptyAndSampleHomesAtAccessibilityTextSize() {
        var app = launch(largeType: true)
        let start = app.buttons["home.primaryAction"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        reveal(start, in: app)
        XCTAssertTrue(start.isHittable)
        assertWithinScreenWidth(start, in: app)
        screenshot(app, name: "Empty home at accessibility text size")
        app.terminate()
        app = launch(samples: true, largeType: true)
        let shared = app.buttons["home.primaryAction"]
        XCTAssertTrue(shared.waitForExistence(timeout: 15))
        reveal(shared, in: app)
        XCTAssertTrue(shared.isHittable)
        assertWithinScreenWidth(shared, in: app)
        screenshot(app, name: "Fictional sample home at accessibility text size")
    }
}
