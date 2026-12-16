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

    private func dragInApplication(_ app: XCUIApplication, from start: CGVector, to end: CGVector) {
        // Freeze Application dimensions before synthesizing the gesture. Remote
        // picker snapshots can scale Window frames and lazily normalized points.
        let bounds = app.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let first = origin.withOffset(CGVector(dx: bounds.width * start.dx, dy: bounds.height * start.dy))
        let last = origin.withOffset(CGVector(dx: bounds.width * end.dx, dy: bounds.height * end.dy))
        first.press(forDuration: 0.05, thenDragTo: last)
    }

    /// Deterministic settle wait: returns once the element's frame is unchanged
    /// across consecutive polls (scroll deceleration / sheet animation done),
    /// instead of sleeping or tapping a still-moving control. Bounded and
    /// non-asserting; the caller's own assertions still decide pass/fail.
    private func waitForStableFrame(_ element: XCUIElement, timeout: TimeInterval = 3) {
        var lastFrame: CGRect?
        var stablePolls = 0
        let stable = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard element.exists else { return false }
            let frame = element.frame
            if frame == lastFrame { stablePolls += 1 } else { lastFrame = frame; stablePolls = 0 }
            return stablePolls >= 2
        }, object: nil)
        _ = XCTWaiter.wait(for: [stable], timeout: timeout)
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<16 {
            if element.exists && element.isHittable { return }
            // Static status text can sit fully on screen yet report not hittable
            // when clipped by chrome; a frame inside the safe band is visible.
            if element.exists, element.frame.height > 0 {
                let top = app.navigationBars.firstMatch.frame.maxY
                let bottom = app.tabBars.firstMatch.exists ? app.tabBars.firstMatch.frame.minY : app.frame.maxY
                if element.frame.minY >= top && element.frame.maxY <= bottom { return }
            }
            let exists = element.exists
            let frame = exists ? element.frame : .zero
            let top = app.navigationBars.firstMatch.frame.maxY
            let moveUp = !exists || frame.height == 0 || frame.midY > top
            // Keep drags out of nested fields, sliders and horizontal suggestion rows.
            dragInApplication(app, from: CGVector(dx: 0.03, dy: moveUp ? 0.75 : 0.30),
                              to: CGVector(dx: 0.03, dy: moveUp ? 0.30 : 0.75))
            if element.exists { waitForStableFrame(element, timeout: 2) }
        }
        XCTFail("Element should be reachable by scrolling: \(element). Hierarchy: \(app.debugDescription)")
    }

    private func revealCapture(_ element: XCUIElement, viewport identifier: String, in app: XCUIApplication) {
        let viewport = app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        XCTAssertTrue(viewport.waitForExistence(timeout: 15), "Capture viewport must exist: \(identifier)")
        for _ in 0..<16 {
            if element.exists && element.isHittable { return }
            let bounds = viewport.frame
            XCTAssertGreaterThan(bounds.height, 0)
            let below = !element.exists || element.frame.midY > bounds.midY
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let x = bounds.minX + min(12, bounds.width * 0.03)
            let start = origin.withOffset(CGVector(dx: x, dy: bounds.minY + bounds.height * (below ? 0.75 : 0.30)))
            let end = origin.withOffset(CGVector(dx: x, dy: bounds.minY + bounds.height * (below ? 0.30 : 0.75)))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTFail("Capture control must be reachable within \(identifier): \(app.debugDescription)")
    }

    private func confirmAlert(_ title: String, action: String, in app: XCUIApplication) {
        let alert = app.alerts[title]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        // Newer SwiftUI may expose both the labelled wrapper and its nested button.
        let button = alert.buttons.matching(identifier: action).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 5), .completed,
                       "Alert action must become hittable: \(action)")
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
            dragInApplication(app, from: CGVector(dx: 0.03, dy: moveUp ? 0.75 : 0.30),
                              to: CGVector(dx: 0.03, dy: moveUp ? 0.30 : 0.75))
            if element.exists { waitForStableFrame(element, timeout: 2) }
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
        let profile = app.tabBars.buttons["Profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: profile)
        XCTAssertEqual(XCTWaiter.wait(for: [hittable], timeout: 10), .completed)
        profile.tap()
        XCTAssertTrue(app.navigationBars["Profile"].waitForExistence(timeout: 10))
        return (app, token)
    }

    private func tapVisibleNativeLabel(_ label: String, in app: XCUIApplication) -> Bool {
        // Targeted element-type queries only: broad descendants(.any)
        // snapshots into the remote Files process can fail hard while the
        // picker transitions ("Failed to resolve remote element AX element").
        let predicate = NSPredicate(format: "label == %@ OR identifier == %@", label, label)
        for query in [app.buttons, app.cells] {
            if let element = query.matching(predicate).allElementsBoundByIndex
                .first(where: { $0.exists && $0.isHittable }) {
                element.tap()
                return true
            }
        }
        return false
    }

    private func nativeLabelIsHittable(_ label: String, in app: XCUIApplication) -> Bool {
        let predicate = NSPredicate(format: "label == %@ OR identifier == %@", label, label)
        return [app.buttons, app.cells].contains { query in
            query.matching(predicate).allElementsBoundByIndex.contains { $0.exists && $0.isHittable }
        }
    }

    private func nativePickerCancel(in app: XCUIApplication) -> XCUIElement {
        // iOS 26 can expose the same native toolbar action as Button or Other.
        // Targeted queries only (see tapVisibleNativeLabel).
        let other = app.otherElements.matching(NSPredicate(format: "label == %@", "Cancel")).firstMatch
        return other.exists ? other : app.buttons["Cancel"]
    }

    /// The exporter's picker can expose a ghost "Cancel" Other whose frame
    /// exactly overlaps the overflow ("More") button while the filename
    /// keyboard is up; tapping it taps More, not Cancel (observed in CI
    /// 2026-12-16: Cancel and OverflowBarButtonItem both at (236.5, 60)).
    /// A real Cancel is a Button, or an Other not coincident with More.
    private func realNativePickerCancel(in app: XCUIApplication) -> XCUIElement? {
        let predicate = NSPredicate(format: "label == %@", "Cancel")
        let candidates = (app.buttons.matching(predicate).allElementsBoundByIndex
            + app.otherElements.matching(predicate).allElementsBoundByIndex)
            .filter { $0.exists && $0.frame.width > 0 && $0.frame.height > 0 }
        if let button = candidates.first(where: { $0.elementType == .button }) { return button }
        let more = app.buttons.matching(NSPredicate(format: "label == %@", "More")).firstMatch
        let moreFrame = more.exists ? more.frame : .zero
        return candidates.first { $0.frame != moreFrame }
    }

    private func nativePickerIsPresented(in app: XCUIApplication) -> Bool {
        // Stable picker identifiers only. Querying the Cancel element here
        // hammered the remote Files process during dismissal transitions and
        // intermittently failed hard on stale remote AX elements.
        app.otherElements["Browse View (Picker)"].firstMatch.exists ||
            app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].exists
    }

    private func waitNativePickerDismissed(in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let browse = app.otherElements["Browse View (Picker)"].firstMatch
        let gone = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: browse)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed &&
            app.navigationBars["Profile"].waitForExistence(timeout: 5)
    }

    private func settleProfileAfterNativePicker(in app: XCUIApplication) {
        XCTAssertEqual(app.state, .runningForeground, "Picker cancellation must return to the running app")
        // Functional settle only: Profile is frontmost, the picker is gone and
        // the tab bar is usable again. Do not assert window/application frame
        // geometry: hosted iOS 26 snapshots can retain a uniformly scaled
        // (half-size) window after the remote Files view dismisses even when
        // the app has returned correctly, which failed otherwise-good runs.
        XCTAssertTrue(waitNativePickerDismissed(in: app, timeout: 15),
                      "Profile must return after native cancellation: \(app.debugDescription)")
        XCTAssertTrue(app.tabBars.buttons["Profile"].waitForExistence(timeout: 5))
    }

    /// Tap the native picker's Cancel control by screen coordinate.
    /// The toolbar element's accessibility hit point is unreliable on hosted
    /// iOS 26 simulators (invalid (-1, -1) for both Button and Other roles),
    /// and its frame can be reported in a uniformly scaled window, so
    /// normalize the frame through the reported window and map it onto the
    /// application frame. Returns false if no usable Cancel frame is exposed.
    private func tapNativePickerCancel(_ cancel: XCUIElement, in app: XCUIApplication) -> Bool {
        // Single query, single frame read, no polling: repeated
        // allElementsBoundByIndex / frame queries into the remote picker
        // during its transitions fail on stale AX elements. The caller's
        // bounded gesture loop re-checks between attempts.
        let bounds = cancel.frame
        let window = app.windows.firstMatch.frame
        guard window.width > 0, window.height > 0, window.contains(bounds) else { return false }
        let normalized = CGVector(dx: (bounds.midX - window.minX) / window.width,
                                  dy: (bounds.midY - window.minY) / window.height)
        let application = app.frame
        let target = app.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: normalized.dx * application.width, dy: normalized.dy * application.height))
        print("Native Cancel screen point: \(target.screenPoint) window=\(window) app=\(application) cancel=\(bounds)")
        target.tap()
        return true
    }

    /// Browse View frame in application coordinates. Hosted iOS 26 snapshots
    /// can report the whole window at half size, so element frames must be
    /// scaled through the reported window before mixing with app coordinates
    /// (an unscaled sheet top of 20 put the grabber drag in the status bar).
    private func nativePickerSheetTop(in app: XCUIApplication) -> CGFloat {
        let browse = app.otherElements["Browse View (Picker)"].firstMatch
        let window = app.windows.firstMatch.frame
        guard browse.exists, window.height > 0 else { return 0 }
        return browse.frame.minY / window.height * app.frame.height
    }

    private func swipeNativePickerDown(in app: XCUIApplication) {
        // Drag from the sheet's grabber (just below the Browse View top edge)
        // with enough velocity to fling the sheet; a slow drag starting in
        // the navigation bar is consumed without dismissing.
        let application = app.frame
        let sheetTop = nativePickerSheetTop(in: app)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let startY = sheetTop > 0 ? sheetTop + 8 : application.height * 0.08
        let start = origin.withOffset(CGVector(dx: application.width * 0.5, dy: startY))
        let end = origin.withOffset(CGVector(dx: application.width * 0.5, dy: application.height * 0.97))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 1200, thenHoldForDuration: 0)
    }

    /// Tap the dimmed area above the picker sheet, which dismisses a
    /// page-sheet presentation. Returns false when the sheet is full-height.
    private func tapAboveNativePicker(in app: XCUIApplication) -> Bool {
        let sheetTop = nativePickerSheetTop(in: app)
        guard sheetTop > 16 else { return false }
        let application = app.frame
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: application.width * 0.5, dy: sheetTop / 2))
            .tap()
        return true
    }

    private func cancelNativePicker(in app: XCUIApplication) {
        let browse = app.otherElements["Browse View (Picker)"].firstMatch
        XCTAssertTrue(browse.waitForExistence(timeout: 45) || nativePickerIsPresented(in: app),
                      "A native picker must appear before cancellation: \(app.debugDescription)")
        // The iOS 26 picker is full-screen: its Cancel (close) control is the
        // reliable dismissal path, swipe-to-dismiss is not. The exporter may
        // open with the filename keyboard up and only a ghost Cancel over the
        // More button; then the keyboard must be dismissed before the sheet
        // can be swiped away or a real Cancel appears. Each attempt picks the
        // applicable gesture from the observed state and waits for actual
        // dismissal before trying the next.
        var keyboardDismissed = false
        var backTaps = 0
        for attempt in 1...7 {
            // A real Cancel can appear/disappear as the toolbar settles (the
            // ghost-over-More race), so a failed Cancel tap is not fatal:
            // fall through to the next gesture on the next attempt. Inside a
            // folder the exporter shows Back/More/Save and no Cancel at all;
            // navigating back to the picker root is where Cancel appears.
            let back = app.buttons["BackButton"]
            if let cancel = realNativePickerCancel(in: app), tapNativePickerCancel(cancel, in: app) {
                // tapped; dismissal is observed below
            } else if !keyboardDismissed, app.keyboards.firstMatch.exists,
                      app.keyboards.firstMatch.buttons["Done"].exists,
                      app.keyboards.firstMatch.buttons["Done"].isHittable {
                keyboardDismissed = true
                app.keyboards.firstMatch.buttons["Done"].tap()
            } else if backTaps < 3, back.exists, back.isHittable {
                backTaps += 1
                back.tap()
            } else if attempt == 5, tapAboveNativePicker(in: app) {
                // tapped dimming area; dismissal is observed below
            } else {
                swipeNativePickerDown(in: app)
            }
            if waitNativePickerDismissed(in: app, timeout: 6) {
                settleProfileAfterNativePicker(in: app)
                return
            }
            screenshot(app, name: "Native-picker-dismissal-attempt-\(attempt)")
        }
        XCTFail("Native picker must actually dismiss after bounded cancellation gestures: \(app.debugDescription)")
    }

    private func localDocuments(in app: XCUIApplication) {
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.nativePickerIsPresented(in: app)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [opened], timeout: 45), .completed,
                       "Native document picker must open")
        // The exporter can open directly in the destination folder with the
        // filename field focused; navigating "back" via the On My iPhone
        // back button would leave it. Already-there is a valid arrival.
        let filename = app.textFields["DOCPicker.filenameTextField"]
        let saveVisible = ["Export", "Save", "Move"].contains { name in
            let button = app.buttons[name].firstMatch
            return button.exists && button.isHittable
        }
        let inHeartSyncFolder = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "HeartSync, Actions"))
            .firstMatch.exists
        if filename.exists || saveVisible || inHeartSyncFolder { return }
        // File Provider navigation is asynchronous: after each tap the next
        // location list enumerates over time. Wait for an actual hittable
        // target before every tap (the previous one-shot checks could burn
        // all attempts before the picker finished loading), and never tap
        // the same navigation label twice.
        var attempted: Set<String> = []
        for _ in 0..<8 {
            let targets = ["HeartSync", "On My iPhone", "Locations", "Browse"]
                .filter { $0 == "HeartSync" || !attempted.contains($0) }
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                targets.contains { self.nativeLabelIsHittable($0, in: app) }
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed,
                           "Picker must expose a local navigation target: \(app.debugDescription)")
            if tapVisibleNativeLabel("HeartSync", in: app) {
                // Folder contents enumerate after navigation; callers wait for
                // the specific file / save action they need.
                waitForStableFrame(app.otherElements["Browse View (Picker)"].firstMatch, timeout: 2)
                return
            }
            var tapped = false
            for label in ["On My iPhone", "Locations", "Browse"] where !attempted.contains(label) {
                if tapVisibleNativeLabel(label, in: app) {
                    attempted.insert(label)
                    tapped = true
                    break
                }
            }
            if !tapped { break }
        }
        XCTFail("Cannot reach local HeartSync Documents through the native picker: \(app.debugDescription)")
    }

    private func selectNativeBackup(_ stem: String, excluding excluded: String = "", in app: XCUIApplication) {
        localDocuments(in: app)
        let predicate = excluded.isEmpty ? NSPredicate(format: "label BEGINSWITH %@", stem) :
            NSPredicate(format: "label BEGINSWITH %@ AND NOT label BEGINSWITH %@", stem, excluded)
        // File Provider enumeration continues after folder navigation finishes.
        // Wait for the actual selectable item rather than taking one early
        // snapshot. Targeted element-type queries only (see above).
        func selectableEntry() -> XCUIElement? {
            for query in [app.cells, app.staticTexts] {
                if let entry = query.matching(predicate).allElementsBoundByIndex
                    .first(where: { $0.exists && $0.isHittable }) {
                    return entry
                }
            }
            return nil
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            selectableEntry() != nil
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed,
                       "Native file must become selectable: \(stem)")
        guard let entry = selectableEntry() else {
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
        // A tap synthesized while the form is still decelerating can land on
        // the wrong row or miss entirely, which presented as "picker never
        // appeared". Wait for the frame to settle first.
        waitForStableFrame(control)
        control.tap()
    }

    /// Waited form of the Home primary-action label assertions: tab switches
    /// and sheet dismissals update the label asynchronously.
    private func assertHomePrimaryLabel(contains text: String, in app: XCUIApplication) {
        let primary = app.buttons["home.primaryAction"]
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        let expected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            primary.exists && primary.label.contains(text)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expected], timeout: 10), .completed,
                       "Home primary action must contain '\(text)', was '\(primary.label)'")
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
        assertHomePrimaryLabel(contains: "View your shared check-in", in: app)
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
        // The exporter's confirmation action appears only after the destination
        // folder finishes loading; wait for it rather than snapshotting once.
        let saveReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            ["Export", "Save", "Move"].contains { name in
                let button = app.buttons[name].firstMatch
                return button.exists && button.isHittable
            }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [saveReady], timeout: 20), .completed,
                       "Native save action must become visible: \(app.debugDescription)")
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
        assertHomePrimaryLabel(contains: "Start today’s check-in", in: app)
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
        assertHomePrimaryLabel(contains: "Start today’s check-in", in: app)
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
        revealCapture(begin, viewport: "onboarding.scroll", in: app)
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
        revealCapture(savePartner, viewport: "couple.form", in: app)
        XCTAssertFalse(savePartner.isEnabled)
        let consent = app.switches["couple.consent"]
        revealCapture(consent, viewport: "couple.form", in: app)
        screenshot(app, name: "Review-04-Together-before-consent-simulator")
        consent.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        let agreed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: consent)
        XCTAssertEqual(XCTWaiter.wait(for: [agreed], timeout: 5), .completed)
        revealCapture(savePartner, viewport: "couple.form", in: app)
        XCTAssertTrue(savePartner.isEnabled)
        savePartner.tap()
        let summary = app.staticTexts["couple.summary"]
        revealCapture(summary, viewport: "couple.form", in: app)
        screenshot(app, name: "Review-05-Together-conversation-simulator")
        app.navigationBars["Together"].buttons["Done"].tap()
        app.buttons.matching(NSPredicate(format: "label == %@", "Moments")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Moments"].waitForExistence(timeout: 5))
        let saved = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Fictional demo: We took a walk and listened.")).firstMatch
        revealCapture(saved, viewport: "moments.list", in: app)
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
        XCTAssertTrue(copied.label.hasPrefix("Backup copied on this device."), "Confirm copy succeeded before clearing fictional history")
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
        let loadSamples = app.buttons["onboarding.recovery.sample"]
        revealCapture(loadSamples, viewport: "onboarding.scroll", in: app)
        loadSamples.tap()
        confirmAlert("Load fictional sample data?", action: "Cancel", in: app)
        XCTAssertTrue(notNow.waitForExistence(timeout: 5), "Cancel must stay on the empty-history screen")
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
        let start = app.buttons["onboarding.primary"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        let viewport = app.scrollViews["onboarding.scroll"]
        XCTAssertTrue(viewport.exists)
        XCTAssertTrue(start.isHittable, "The first check-in should be reachable without scrolling")
        XCTAssertTrue(viewport.frame.contains(start.frame), "The entire Start button should be onscreen")
        XCTAssertLessThanOrEqual(disclosure.frame.maxY, start.frame.minY,
                                 "Present the shared-device disclosure before Start")
        screenshot(app, name: "Welcome disclosure and Start action without scrolling")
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
        revealCapture(persistedReflection, viewport: "couple.form", in: app)
        XCTAssertTrue(persistedReflection.exists)
        let summary = app.staticTexts["couple.summary"]
        revealCapture(summary, viewport: "couple.form", in: app)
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

extension HeartSyncFlowUITests {
    /// Onboarding at the largest accessibility text size: the shared-device
    /// disclosure and the primary action must both be reachable (scrolling is
    /// allowed) and the primary action must not be clipped horizontally.
    func testOnboardingAtAccessibilityTextSize() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "--reset",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let disclosure = app.staticTexts["brand.privacy"]
        XCTAssertTrue(disclosure.waitForExistence(timeout: 15))
        XCTAssertTrue(disclosure.label.contains("same device"))
        let start = app.buttons["onboarding.primary"]
        revealCapture(start, viewport: "onboarding.scroll", in: app)
        XCTAssertTrue(start.isHittable, "Start must be reachable at accessibility text size")
        assertWithinScreenWidth(start, in: app)
        screenshot(app, name: "Onboarding at accessibility text size")
        start.tap()
        XCTAssertTrue(app.navigationBars["Check-In"].waitForExistence(timeout: 10))
    }
}
