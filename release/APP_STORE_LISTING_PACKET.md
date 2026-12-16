# HeartSync App Store listing packet (v1, local-first)

Candidate material for Amartya's approval — **nothing here is submitted**.
Copy source: [APP_STORE_COPY.json](APP_STORE_COPY.json). Screenshots:
[STORE_CAPTURE_PACKET.md](STORE_CAPTURE_PACKET.md). Privacy/support pages:
[site/privacy.html](site/privacy.html), [site/support.html](site/support.html)
(drafts with marked fields until Amartya approves identity/contact/date).

## Identity (from the project file, confirm before archive)

- Bundle ID: `com.amartyakarmakar.heartsync`
- Version / build: 1.0 (1) — bump build for every TestFlight upload
- Deployment target: iOS 17.0, iPhone + iPad
- Development team in project: `T8K9L82F82` (confirm this is the paid
  Apple Developer Program team that will sign the archive)

## Listing fields

- Name: HeartSync
- Subtitle: A small pause, together
- Promotional text / description / keywords / category: as in
  APP_STORE_COPY.json (Lifestyle). Description already states no account,
  no sync, shared-device visibility, unencrypted JSON backups, and
  not-medical-advice. Keep those sentences.
- Support URL / Privacy policy URL: **unset, not live** — `release/site/`
  is publish-ready except the `[AMARTYA: ...]` identity/email/date fields.
  The manual, placeholder-gated `.github/workflows/pages.yml` can publish
  it to GitHub Pages once Amartya enables Pages (Settings → Pages →
  Source: GitHub Actions), fills/approves the fields and dispatches it.
  Would-be URLs (**pending, do not submit until they resolve**):
  `https://amartya2001-droid.github.io/HeartSync/support.html` and
  `https://amartya2001-droid.github.io/HeartSync/privacy.html`.
  After publication, open both independently, record the real HTTPS URLs
  in APP_STORE_COPY.json and re-run `python3 scripts/beta_preflight.py`.
  Do not invent URLs.

## App Privacy answers (match the shipped binary, verify at submission)

- Data collection: **Data Not Collected** — no accounts, backend, analytics,
  tracking or third-party SDKs in the current source; the bundled
  `PrivacyInfo.xcprivacy` declares app-owned UserDefaults access (CA92.1),
  no tracking domains, no developer data collection.
- User-initiated exports (JSON backup, clipboard, share sheet) are not
  developer collection; they go where the user sends them.
- If any SDK/backend is added later, these answers must be redone first.

## Age rating / review notes (draft)

- No user-generated content leaves the device; no accounts, chat or web
  views. One optional one-time in-app purchase (below). Expected rating 4+;
  answer the questionnaire truthfully at submission.
- Review note draft: "HeartSync is a shared-device couples check-in. No
  account or login is required or available. To see sample content, load the
  explicitly fictional sample data from Profile. Check-ins are stored only
  on device; JSON backup export/restore is user-initiated from
  Profile → Data safety. HeartSync Premium is an optional one-time
  non-consumable in-app purchase (extended 30-day trends) under
  Profile → HeartSync Premium; the free core needs no purchase."

## In-app purchase: HeartSync Premium (Amartya's App Store Connect steps)

- Product ID: `com.amartyakarmakar.heartsync.premium`, non-consumable,
  one-time. Proposed price CAD $9.99 — the app displays whatever price
  StoreKit returns and hard-codes none.
- Unlocks exactly: extended trends (30-day energy/connection averages for
  both people, days checked in together, week-over-week average-connection
  change). Check-in, Moments, weekly summary and backup export/import stay
  free. No account/sync is added.
- **Not created yet.** Before submission Amartya must: accept the Paid Apps
  agreement and complete tax/banking in App Store Connect; create the IAP
  with the product ID, display name/description from APP_STORE_COPY.json
  (`in_app_purchase`) and CAD $9.99 pricing; add an IAP review screenshot
  (the Profile → HeartSync Premium paywall) and review notes; attach the
  IAP to the app version so it is reviewed with it.
- Paywall Terms/Privacy links are marked "pending publication" in-app;
  publish the real URLs (above) and wire them in before release — do not
  submit with placeholder legal links if review requires them.
- App Privacy: purchases are processed by Apple via StoreKit; the app
  stores only a local entitlement-cache boolean and sends the developer
  nothing. Re-verify the "Data Not Collected" answers against the shipped
  binary at submission rather than assuming.
- Local testing: `HeartSync/Supporting/HeartSync.storekit` (Canadian
  storefront, 9.99) is wired into the shared scheme's Run action.

## Screenshots

Use the Release review captures workflow artifacts on the exact reviewed
commit; inspect all six frames (welcome, home, check-in, together consent,
conversation, moments) on iPhone and iPad classes per STORE_CAPTURE_PACKET.md.
Simulator captures are candidates, not approved assets, until Amartya
approves them. Fictional data only.

## Submission sequence (Amartya's Apple account steps)

1. Confirm Apple Developer Program membership + team; register bundle ID /
   create the App Store Connect app record if not done.
2. Publish privacy/support pages; fill URLs above; preflight green.
3. Archive/upload: either Xcode (Product → Archive → Distribute App) or the
   manual `.github/workflows/testflight.yml` after adding the
   `ASC_KEY_ID` / `ASC_ISSUER_ID` / `ASC_PRIVATE_KEY` repository secrets
   (see RELEASE_CHECKLIST.md). Export options:
   `release/ExportOptions.plist` (team `T8K9L82F82`, unconfirmed).
4. Device + VoiceOver pass on the TestFlight build (RELEASE_CHECKLIST.md).
5. Complete listing, privacy answers, age rating, and the Premium IAP
   (Paid Apps agreement/tax/banking, product, pricing, review screenshot);
   submit for review with the IAP attached.
6. Only after a real distribution URL exists, record it in README.
