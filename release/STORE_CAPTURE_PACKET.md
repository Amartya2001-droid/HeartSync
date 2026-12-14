# Six-screen review capture packet

These are **simulator review materials**, not approved store assets or physical iPhone captures. Amartya still owns the six physical captures, legibility/device/VoiceOver review, final screenshots and submission sizes described in [MARKETING.md](../MARKETING.md#4-app-store-screenshot-plan). No signed build, live URL, owner approval or complete App Store set is implied.

`testCaptureSixScreenFictionalReviewSequence` uses the real app in the isolated DEBUG UI-test suite. It starts empty, enters a clearly fictional reflection through the UI, requires partner consent and saves both perspectives. It records these attachments only after the relevant assertions succeed:

| Attachment name | Actual state | Marketing plan |
| --- | --- | --- |
| Review-01-Welcome-simulator | Welcome and shared-device disclosure | Frame 1 |
| Review-02-Home-before-check-in-simulator | Empty Home with Start today's check-in | Frame 2 |
| Review-03-Check-In-ratings-simulator | Check-In energy/connection controls | Frame 3 |
| Review-04-Together-before-consent-simulator | Partner consent before saving | Frame 4 |
| Review-05-Together-conversation-simulator | Rule-based conversation after both save | Frame 5 |
| Review-06-Moments-simulator | The saved fictional entry in Moments | Frame 6 |

CI exports the original screenshots and attachment manifest in ios-test-results; simulator-review-screenshots contains the PNGs. Check the exact-head run and manifest for names, simulator identity and successful case completion. No generated mockups or scaled review images should be labelled as verified device captures. Captions remain the reviewed candidates in MARKETING.md; no timing/clinical claims are added here.

Before submission, Amartya must supply/approve genuine captures for the required supported iPhone/iPad classes and locales, review status bars/legibility/consent/sample disclosure, approve icon/metadata, and provide real policy/support destinations. Follow [Apple's screenshot requirements](https://developer.apple.com/help/app-store-connect/manage-app-information/upload-app-previews-and-screenshots/). The agent prepares source, reproducible review evidence and fixes; pending physical captures are not silently replaced with simulator images.

## Reproducible device-class candidates

The separate **Release review captures** workflow runs only the six-screen capture case, not the full regression suite. Normal CI remains unfiltered and must independently pass. Run it from GitHub Actions on the reviewed ref, or reproduce its commands on a Mac with Xcode 26.3. It selects available iOS 26+ simulators by exact device class and fails rather than substituting a smaller/older device:

| Profile | Simulator | Native portrait pixels |
| --- | --- | --- |
| iphone-medium | iPhone 16 Pro | 1206 × 2622 |
| iphone-large | iPhone 16 Pro Max | 1320 × 2868 |
| ipad-13 | iPad Pro 13-inch (M4 or M5) | 2064 × 2752 |

The capture case explicitly uses portrait and en_US with fictional data. Each `review-<profile>` artifact contains xcresult, original attachments, device/runtime selection, test log and (only after successful packaging) ReviewCandidates. The packager requires six uniquely named original PNG attachments at the expected native resolution, rejects missing/duplicate/wrong-size/path-escaping inputs, retains original PNG bytes and creates JPEG candidates without resizing. JPEG removes the alpha-channel issue; original PNGs are retained even if they have alpha. The audit records source commit, runtime/device/UDID, dimensions and file hashes, with status **simulator-candidate-not-approved**. It does not certify visual composition, legal rights or store acceptance. The fallback cancellation path and full backup suite are not exercised by this capture-only workflow.

Apple's [screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) were checked November 30, 2026: the current table includes the medium Dynamic Island iPhone and 13-inch iPad requirements, these native portrait sizes, and no alpha/transparency. Recheck the current App Store Connect requirements before uploading; a matching size is only a technical prerequisite. Large-iPhone coverage is additional review evidence. These English portrait candidates do not establish all locales, landscape or physical-device acceptance, nor replace Amartya's requested six physical captures.

### Verify a downloaded packet

Use the exact source commit from the reviewed workflow run, not from the file being checked:

```sh
python3 scripts/release_captures.py verify --profile iphone-medium \
  --output path/to/unpacked-artifact --commit YOUR_FULL_REVIEWED_COMMIT_SHA
```

Repeat for the large iPhone and iPad profiles. The check ties the file names, hashes and
PNG dimensions to the packet and compares its declared commit with your expected commit.
Always download from the trusted workflow run: the packet is not cryptographically
signed, and a successful check does not approve the screenshots or a release.
