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
