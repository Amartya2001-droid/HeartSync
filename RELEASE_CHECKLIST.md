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

## Distribution decisions — pending Amartya

- Confirm bundle registration, developer team, provisioning and final version/build numbers.
- Approve branding and real App Store screenshot/device classes and copy.
- Supply/approve real support and privacy-policy destinations and complete privacy/required-reason API review.
- Configure signing and choose TestFlight/App Store distribution. Do not commit credentials or signing secrets.
- Record the real distribution URL in the README only after release. Do not mark this checklist complete from a green simulator run alone.

## Candidate capture evidence

- Run the separate Release review captures workflow on the exact reviewed ref; inspect all three device-class artifacts and capture-audit.json files using [the packet](release/STORE_CAPTURE_PACKET.md).
- Check all six frames visually on iPhone and iPad. Confirm consent, fictional data, legibility, cropping and status bars; approve final captions/assets and all required locales/sizes separately.
- Capture-only XCTest success is not the full native regression gate. Keep normal portable/native CI and unsigned Release/manifest checks green independently.
- Native-resolution simulator JPEG candidates are not approved assets, physical-device/VoiceOver acceptance, a signed archive or submission evidence.
