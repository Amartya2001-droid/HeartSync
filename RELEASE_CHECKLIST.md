# HeartSync release checklist

The app is **not live**. This checklist separates a tested source build from release approval.

## Source/CI review

- Review the feature PR and exact-head CI. Scipio owns merges; the agent must not self-merge.
- Run the shared `HeartSync` scheme, including unit and UI test targets.
- Inspect exported simulator captures and follow [QA_CHECKLIST.md](QA_CHECKLIST.md).
- Review the candidate icon, metadata and copy in [release/ASSET_GUIDE.md](release/ASSET_GUIDE.md).
- Confirm fresh install, paired check-in/relaunch, profile validation, backup restore/cancel and unreadable-state recovery.

## Amartya's Xcode/device/VoiceOver review — pending

- Inspect the icon on a real Home Screen and the native launch background.
- Review onboarding, all four tabs, empty/recovery states, keyboard and share/clipboard flows.
- Check VoiceOver reading order and consent, Dynamic Type, small-phone/iPad and landscape layouts beyond the focused CI assertions.
- Review local persistence and both-response JSON backups on device; store a backup safely before destructive tests.

## Candidate metadata and build identity

Run from the repo root:

```sh
python3 scripts/beta_preflight.py
```

The current unpublished candidate should report missing support and privacy URLs.
Once approved, compare the exact app in the reviewed Release archive to the intended
bundle ID, version and build using `--bundle`, `--bundle-id`, `--version` and `--build`
together. An identity match does not check a signature. Open the URLs independently,
review the privacy answers, and complete signing, device review and distribution separately.

## Signing / TestFlight preparation (prepared, not executed)

- Signing is automatic (`CODE_SIGN_STYLE = Automatic` on every target) with
  `DEVELOPMENT_TEAM = T8K9L82F82` in the project. **That team ID is
  unconfirmed** — Amartya must confirm it is his paid Apple Developer
  Program team before any archive. The shared scheme already archives the
  Release configuration.
- Entitlements review: no `.entitlements` file exists and none is needed
  today — no iCloud, push, app groups, associated domains or Sign in with
  Apple. File sharing is declared in `Info.plist`
  (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`). Add an
  entitlements file only when a capability actually requires one, and redo
  the privacy answers at the same time.
- `release/ExportOptions.plist`: `app-store-connect`, automatic signing,
  team `T8K9L82F82` (unconfirmed, above), symbols uploaded, destination
  `export` so exporting never uploads by itself.
- `.github/workflows/testflight.yml` is **manual dispatch only**. Before
  its first run Amartya must: (1) confirm the team, (2) register bundle ID
  `com.amartyakarmakar.heartsync` and create the App Store Connect app
  record, (3) create an App Store Connect API key (Users and Access →
  Integrations → App Store Connect API, App Manager or Admin role) and add
  repository secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`
  (full `.p8` contents; never commit the key). The workflow fails clearly,
  naming any missing secret, before archiving; it takes a required build
  number input that must exceed every previous upload for the version.
  A successful upload only starts App Store Connect processing: export
  compliance, tester assignment and the device/VoiceOver pass remain.
- Local alternative: Xcode → Product → Archive with the same team, then
  Distribute App → App Store Connect. Bump the build number per upload.

## Privacy/support pages (publish-ready, NOT published)

- `release/site/privacy.html` and `release/site/support.html` are complete
  drafts except the marked `[AMARTYA: ...]` fields (publisher identity,
  support email, effective date, final approval). Do not invent them.
- `.github/workflows/pages.yml` is **manual dispatch only** and refuses to
  run while any placeholder remains. Adding it does not enable GitHub
  Pages: Amartya must enable Pages (Settings → Pages → Source: GitHub
  Actions), fill and approve the fields, then dispatch the workflow.
- Would-be URLs once published (**pending — not live, do not submit them**):
  `https://amartya2001-droid.github.io/HeartSync/privacy.html` and
  `https://amartya2001-droid.github.io/HeartSync/support.html`.
  `APP_STORE_COPY.json` keeps both URLs `null`, so
  `scripts/beta_preflight.py` correctly keeps reporting them blocked until
  real URLs are recorded after publication and opened independently.

## Distribution decisions — pending Amartya

- Confirm bundle registration, developer team (`T8K9L82F82` unconfirmed), provisioning and final version/build numbers.
- Approve branding and real App Store screenshot/device classes and copy.
- Supply/approve real support and privacy-policy destinations (identity, email, effective date above) and complete privacy/required-reason API review.
- Add the App Store Connect API key secrets and choose TestFlight/App Store distribution. Do not commit credentials or signing secrets.
- Record the real distribution URL in the README only after release. Do not mark this checklist complete from a green simulator run alone.

## Candidate capture evidence

- Run the separate Release review captures workflow on the exact reviewed ref; inspect all three device-class artifacts and capture-audit.json files using [the packet](release/STORE_CAPTURE_PACKET.md).
- Check all six frames visually on iPhone and iPad. Confirm consent, fictional data, legibility, cropping and status bars; approve final captions/assets and all required locales/sizes separately.
- Capture-only XCTest success is not the full native regression gate. Keep normal portable/native CI and unsigned Release/manifest checks green independently.
- Native-resolution simulator JPEG candidates are not approved assets, physical-device/VoiceOver acceptance, a signed archive or submission evidence.
