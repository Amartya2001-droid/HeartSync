# Unpublished privacy and support drafts

**Draft for Amartya's review. Not a published privacy policy or legal certification.** Publisher/legal identity, genuine contact, policy/support hosting URLs and effective date have not been supplied or approved. Do not submit or publish this file unchanged. The release archive, final App Store answers, hosting behavior and any later dependencies must be reviewed before publication.

## Privacy content to review

HeartSync is a shared-device daily check-in app. It records a local partner profile, each person's energy/connection ratings, optional reflections and intentions, draft values and history. Anyone using the same device/app can view the saved responses; there is no separate partner account or private-person boundary.

Current app code stores this state locally using UserDefaults and contains no developer-operated account, backend, remote partner sync, analytics or tracking service. The bundled privacy manifest declares app-owned defaults access and no developer data collection/tracking for this implementation. This statement describes source behavior, not an approved App Store privacy label or the behavior of a future website/SDK.

Users may explicitly save readable JSON backups, copy text or use the system share sheet. JSON backups include both perspectives and are not encrypted archives. Clipboard copies are restricted to this device; this is not a private clipboard or durable storage. Documents saved in the app's Documents folder are available through Files/system file sharing; other selected destinations can include external providers controlled by the user. Recipients/providers may retain copies outside the app's control. Verify compares a selected file without restoring it; import populates a preview, and replacement needs explicit confirmation.

Clear/reset actions change active local data. They are not a promise of secure erasure and do not delete external exports or OS/provider backups. Recovery can retain unreadable local bytes until app data is removed. App deletion can remove local data, so users should retain a reviewed backup first. There is no remote HeartSync account from which the developer can retrieve lost reflections.

Reflection prompts and recorded averages are not medical advice, diagnosis or measured relationship outcomes. Marketing must not promise clinical effects or unverified completion times.

Amartya must add/approve the real publisher identity, contact, effective date, policy/support destinations, applicable rights/retention terms, final collection/privacy answers and any hosting disclosures. No jurisdictional compliance or owner approval is asserted by this draft.

## Support content to review

- Start empty or deliberately choose fictional sample data in Profile. Save your reflection, then pass the device; the partner consents before saving.
- Missing entries: check the same app/install/device. The app has no remote login or partner sync. Clearing or deleting app data can remove local entries.
- Before clearing/uninstalling: save a JSON backup in a location you control. Select Verify backup file to re-read it. Unknown-age mismatch is not proof the file is older; review it before any replacement.
- Restore: Open backup file for review, read the preview, then Restore reviewed backup and explicitly confirm only if replacement is intended. Invalid/unsupported or over-5-MB files are rejected. Never promise every provider will behave identically.
- Unreadable-state recovery: avoid resetting until a valid backup has been reviewed. Starting fresh is explicit and can retain an unreadable copy for troubleshooting.
- Keep private reflections and readable JSON out of public issue reports. A support workflow/contact that can receive sensitive information has not been approved; do not invent one or send private backups automatically.

Reference for final review: [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/), the [source API audit](PRIVACY_API_AUDIT.md), and [current release checklist](../RELEASE_CHECKLIST.md).
