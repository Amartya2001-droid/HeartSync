# HeartSync handoff

## Status

**Not live yet. No TestFlight/App Store distribution URL is recorded.** Source, CI and review artifacts exist; device/VoiceOver acceptance, final store materials, signing and submission remain pending. The November 30, 2026 submission-readiness target is not a release claim.

## Actual product

- Home shows today's next action and a calendar-based seven-day strip; unrecorded days have no assumed score.
- Check-In saves energy, connection, reflection and intention. Continue together hands the same device to the partner, who consents before saving their perspective. The conversation prompt is rule-based, not AI or a clinical assessment.
- Moments retrieves saved entries and both perspectives. Both responses, profile and draft persist locally in a versioned store. Invalid state prompts recovery rather than silently substituting sample data.
- Profile provides profile validation, explicitly fictional sample/reset controls, readable JSON backup export/review/explicit restore, and read-only selected-file verification. Verification never restores or marks an export current. Documents are available in Files; the private store is not a shared document.

There are no remote accounts, partner/cloud sync, notifications or analytics. People sharing the device share access to its local reflections. Backups include both perspectives and are not encrypted archives.

## Verification and demo

Portable checks validate repository configuration, environment selection and privacy packaging. macOS CI uses Xcode 26.3, builds unsigned Release for generic iOS devices, checks the bundled privacy manifest and runs the shared Debug unit/UI suites on iOS 26+. Exact pass/fail/skip counts and artifacts belong to the tested commit's run, recorded in [daily log #7](https://github.com/Amartya2001-droid/HeartSync/issues/7); test presence alone is not proof.

Native local-file picker regressions and the six-screen fictional review sequence are in HeartSyncFlowUITests. They supply evidence for their assertions on the selected simulator/local provider, not iCloud, physical devices, full VoiceOver, every supported layout/OS, a signed archive or App Store acceptance. CI uploads xcresult, attachments, simulator review PNGs and unsigned Release logs.

Follow [DEMO_SCRIPT.md](DEMO_SCRIPT.md), [QA_CHECKLIST.md](QA_CHECKLIST.md), [release/STORE_CAPTURE_PACKET.md](release/STORE_CAPTURE_PACKET.md) and [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md). Use fictional data in a separate test install; never reset real data to rescue a demo.

## Still required

- Agent: remaining QA fixes, reviewed-main regressions, accurate docs/copy/capture preparation, and wiring genuine approved support/privacy links.
- Scipio: PR review and merges; no agent self-merge.
- Amartya: device/VoiceOver and provider acceptance; final branding/screenshots/listing/privacy answers and real URLs/contact; developer-account/app-record readiness; final version/build, provisioning/signing, signed archive/privacy-report/upload validation and distribution/submission.

The technical [privacy API audit](release/PRIVACY_API_AUDIT.md) and [unpublished policy/support drafts](release/POLICY_SUPPORT_DRAFT.md) do not establish approval or a published policy. Issue #1's candidate branding/metadata is separate from final store acceptance. Record a genuine distribution URL only after one exists.
