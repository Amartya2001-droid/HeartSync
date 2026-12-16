# HeartSync QA checklist

## Repeatable simulator coverage

Run the shared `HeartSync` scheme with `xcodebuild test` (the README has the command). GitHub Actions runs the same scheme on an available iPhone simulator, without signing. The suite checks:

- First launch enters Check-In without a second empty-history sheet.
- Home leads to a saved reflection, partner consent is required, both perspectives produce a shared summary, and relaunch preserves the pair.
- Empty/sample Home primary actions remain reachable and within the screen at accessibility text size. Captures are exported for inspection.
- Cancelling clear-history preserves the shared check-in; a confirmed clear followed by a copied JSON restore brings both perspectives back after relaunch. Restore feedback remains beside the restore controls.
- Unreadable-state recovery disables profile/preset/sample/clear actions. An explicitly confirmed fresh start persists an empty state; unit tests verify unreadable bytes are retained and blocked actions do not mutate the recovery state.
- Profile accepts a valid name, explains an oversized name without claiming success, and relaunch retains the last saved name.
- Unit regressions cover profile rollback, unreadable-state backup rejection, calendar-week bounds, supported ritual symbols, backup validation, migration and both-response persistence.

CI artifacts: `ios-test-results` contains the xcresult bundle and exported attachment manifest; `simulator-review-screenshots` contains PNG captures. A passing test is evidence for its assertions, not blanket accessibility or release approval.

## Test reliability (no retries)

CI runs the full XCTest suite exactly once: `-retry-tests-on-failure` /
`-test-iterations` were removed after PR #26 added them to mask native
Files-picker flakes. A portable test (`scripts/test_release_prep.py`) fails
if retry flags return. Root causes found in the 2026-12-14 main failure and
the picker helpers, and the fixes applied:

- **Picker never appeared** (`testNativeBackupFileSaveReopenReviewAndExplicitRestore`,
  45 s wait expired): profile controls were tapped while the form was still
  decelerating after scroll drags, so taps could miss; the exporter also
  toggled `isPresented` in the same state update as its document. Fixes:
  taps wait for a stable element frame, drags wait for scroll settle, and
  the exporter presents on the next run loop after the document commits.
- **Cancellation gestures did not dismiss**: the iOS 26 picker is
  full-screen, so swipe-down from the navigation bar does not dismiss it,
  and the Cancel element's accessibility hit point is invalid (-1, -1) on
  hosted simulators. Fix: coordinate-tap the observed Cancel frame first
  (normalized through the reported, sometimes half-size, window), swipe only
  as a fallback, and observe actual dismissal after each gesture.
- **Geometry settle assertion**: requiring window/application frame ratios
  to match failed runs where iOS 26 retained a half-size snapshot window
  after the remote Files view dismissed, even though the app had returned
  correctly. Replaced with a functional settle (Profile frontmost, picker
  gone, tab bar present).
- **One-shot picker navigation**: local-folder navigation and the exporter
  Save action were checked in single snapshots while File Provider
  enumeration was still running. Both now wait for an actual hittable target.
- **Fixture accumulation**: fictional `HeartSync-QA-*.json` fixtures from
  earlier runs accumulated in Documents, lengthening the picker list. The
  DEBUG UI-testing harness now removes only its own QA fixtures on
  `--reset` (unit-tested to never touch real backups). Disabling UIView
  animations under `--ui-testing` was tried and reverted: picker
  presentation/dismissal got worse, with stale remote AX elements.
- **Ghost Cancel in the exporter** (found when removing retries exposed it
  on 2026-12-16: same head passed the PR run, failed the push run): the
  exporter can open in the destination folder with the filename keyboard up,
  exposing a "Cancel" Other whose frame exactly overlaps the overflow
  ("More") button — tapping it taps More. Cancellation now ignores a Cancel
  coincident with More, dismisses the keyboard first when no real Cancel
  exists, and only then swipes/taps Cancel, observing dismissal each time.
  Folder navigation likewise treats "already in the destination folder"
  (filename field / Save visible) as arrival instead of tapping Back.
  A further run showed the exporter with no keyboard and no real Cancel at
  all, and a race where the ghost briefly counted as real before More
  entered the tree: a failed Cancel tap now falls through to keyboard-Done,
  dimming-area tap and a fast grabber swipe instead of failing the test.
  Those gestures initially mixed half-size snapshot frames with application
  coordinates (sheet top read as 20 instead of 40, putting the drag in the
  status bar); sheet geometry is now scaled through the reported window.
  The exporter inside a folder shows Back/More/Save with no Cancel and is
  not swipe-dismissed by synthesized drags, so cancellation now navigates
  Back toward the picker root, where Cancel appears, before falling back
  to dimming-area/grabber gestures. Broad `descendants(.any)` snapshots
  into the remote Files process also intermittently failed hard
  ("Failed to resolve remote element AX element") during picker
  transitions, so picker queries are now targeted by element type.
- **Cold simulator**: CI now boots the selected simulator and waits for
  `bootstatus` before running tests, like the captures workflow already did.

Residual risk, honestly: the native Files picker is a remote system process;
its presentation/enumeration timing on hosted simulators is outside the app's
control. The waits above are generous and observation-based, but a hosted
runner stall can still fail a picker test. That failure must stay visible
and be diagnosed from the xcresult/logs — not retried away or skipped.

## Accessibility code-level pass (device pass still pending)

- VoiceOver: combined cards that contained buttons/links (existing check-in,
  starter prompts, Moments rows, empty state) used `.combine`, hiding those
  controls; they now use `.contain`. Sliders/steppers/fields carry explicit
  labels, values and hints; consent explains that saving stays off until it
  is turned on, and the disabled Save button says why. Profile status,
  backup and verification messages are announced. Decorative icons are
  hidden; headings carry the header trait.
- Dynamic Type: fixed point sizes (onboarding/check-in titles, metric
  value, icons) now use scalable text styles; paired buttons/pills stack at
  accessibility sizes; onboarding reachability at the largest accessibility
  size is covered by a UI test alongside the existing Home coverage.
- Contrast: blush/coral/sage darkened so text on canvas/white and white
  text on the primary gradient each measure at least 4.5:1 (previously
  roughly 2.0-3.4:1).
- Reduce Motion: the app defines no custom animations; system sheet/tab
  transitions follow the system Reduce Motion setting.
- Not done here: the app forces light appearance
  (`preferredColorScheme(.light)`); a dark-appearance design pass is a
  product decision for Amartya. **The physical-device VoiceOver pass below
  remains Amartya's and is not claimed by any of the above.**

## Physical iPhone acceptance notes

Record app build, iOS version, device model, locale and text size without
participant details. Use a dedicated install and fictional entries. For each test,
record pass/fail/not run; simulator evidence does not fill in a device result.

- Turn on VoiceOver before opening the app. Reach and activate the first check-in,
  adjust both ratings, enter a note, then reach the Save action in swipe order.
- On the partner handoff, confirm the shared-device disclosure is read before opting
  in and that saving remains unavailable until consent is given.
- Test a paired backup in local Files, then independently test one approved external
  provider. Verify without restoring; cancel once and confirm nothing was replaced.
- Swipe to delete a fictional Moment, cancel, then reopen and confirm removal only
  after the destructive confirmation. Relaunch to confirm persistence.
- Repeat primary navigation at the largest accessibility text size and check that
  the keyboard, safe areas and iPad layout do not hide essential actions.

## Short demo / acceptance pass

1. Use a clean install or a separate simulator. Real installs start empty. Onboarding → Start checking in → enter your ratings, reflection and intention → Save → Continue together.
2. Hand the device to a consenting partner. Confirm saving is disabled before consent. Add their response, consent and save. Read the conversation prompt together.
3. Close Together. Home should offer the shared check-in. Relaunch and confirm both perspectives and your reflection remain.
4. Edit your reflection; verify the partner's response remains. Open Moments and search a word from either response.
5. In Profile, save a real partner name and relaunch. An empty/over-limit name must explain that it was not saved.
6. Copy a JSON backup and store it outside the clipboard before any destructive action. Review it: it contains both people's responses. Clear history only after confirming the warning, then restore the valid backup. Invalid JSON must leave the current data unchanged.
7. Use Reset sample data only for an explicitly fictional demo. Home must label it. Clear it before entering real check-ins.

## Backup file regression coverage

- The bounded reader rejects folders, empty/binary data and files over 5 MB. Valid text with an invalid schema cannot enter the restore flow.
- A real temporary-file round trip restores both perspectives with the existing JSON format.
- Preparing/cancelling a file export does not mark it current; the completion receipt must match current data. A stale snapshot or unreadable active state cannot claim a current backup.
- Native picker tests use the simulator's local On My iPhone → HeartSync folder for save/cancel/reopen, valid/invalid verification, preview preservation, and an explicitly confirmed restore/relaunch. They do not authenticate to iCloud or establish external-provider/device behavior. Inspect the exact-head CI results before claiming these paths passed.

- Read-only verification re-reads the selected URL for every request and compares logical state. Unit cases cover match, known earlier export, unknown-origin mismatch, file replacement, invalid/oversized/unreadable input, recovery, profile/partner/sample changes, format/order independence, and result invalidation after local edits. No export marker or persistent data may change.
- Pending manual verification: save a fictional backup, select Verify backup file, confirm a match; edit local data and select the file again; confirm stale only with this session's successful export evidence, otherwise unknown-age mismatch. Replace/delete the file and reselect it to confirm it is re-read. Cancel the picker and check saved data and restore preview remain unchanged. Never auto-restore.

## Amartya's manual checks — pending

These were not performed in this Linux environment:

- VoiceOver reading order, labels, rotor actions and consent controls on all four screens.
- Full small-phone/iPad and landscape layout, large text beyond the specific automated Home assertions, keyboard dismissal and interaction throughout the app.
- Physical-device clipboard permission prompts, share sheets, backup transfer/storage and relaunch after force quit. For file backups: save to an actual local/provider location, cancel export/import, reopen the saved file for preview, confirm restore, and verify editing during an open save panel is not marked backed up by an older file. Check security-scoped provider permissions and unavailable-provider errors.
- App signing, provisioning, privacy/release decisions, TestFlight/App Store distribution.

Do not call these checks passed from CI screenshots alone. The app is not live until a real distribution URL exists.

## Handoff completion gate

A pushed branch, a green run, and a drafted report are not completion. Before ending: confirm tests on the exact head, create the PR, post the daily-log report with its link, and confirm the comment call succeeded. If CI fails, fix the failure and repeat the gate; never publish a passing claim for a failed run.

## Fictional review captures

`testCaptureSixScreenFictionalReviewSequence` records the six states from MARKETING.md using the actual app: welcome, pre-check-in Home, ratings, partner consent before save, conversation prompt and Moments. Attachment names are Review-01 through Review-06 with a simulator suffix. See [the capture packet](release/STORE_CAPTURE_PACKET.md). They are unapproved review images, not physical-device captures or a complete App Store submission set.
