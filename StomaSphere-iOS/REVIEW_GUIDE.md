# Review StomaSphere together

This is the complete native iOS educational prototype, through Phase 6. It has not been submitted to the App Store. No backend, accounts, analytics or cloud sync are configured. Use fictional data for your joint review. The original supplied PDF/screenshots are not bundled because they contain identifiable patient-related material; the requirements are preserved in SPEC.md and CLINICAL_CONTENT.md.

## Start here

1. Read README.md for setup, the complete technology stack and each feature.
2. Read SPEC.md for requirements, decisions, data models and phase boundaries.
3. Read CLINICAL_CONTENT.md for sources, provisional rules and clinician review items.
4. Read VERIFICATION.md for actual test results and remaining device checks.
5. Browse PHASE2_CHANGES.md through PHASE6_CHANGES.md, historical verification in docs/, screenshots and output/pdf/StomaSphere-demo-report.pdf.

## Technology stack

| Area | Implementation |
| --- | --- |
| Platform | iOS 17+, Swift in Swift 5 language mode; verified Xcode 26.6 / Swift compiler 6.3.3 |
| UI | SwiftUI, Observation, Swift Charts; UIKit where needed |
| Storage | SwiftData, fourteen entities, local store excluded from backup, CloudKit disabled |
| Photos | AVFoundation, VisionKit, PhotosUI, Image I/O; sanitized local JPEG files |
| Reminders | UserNotifications; independent logging, appliance/supply and game timer namespaces |
| Reports | UIGraphicsPDFRenderer, PDFKit, native system share sheet |
| Networking | Foundation URLSession; explicit barcode lookup and separately consented optional AI |
| AI | GuidanceProvider protocol, deterministic offline mock, Groq adapter; pinned model in GuidanceContent.swift |
| Secrets | Device-only Security Keychain; parent PIN verifier uses CommonCrypto PBKDF2-HMAC-SHA256 |
| Tests | XCTest and XCUITest; no third-party dependencies |
| Backend | None |

## Run without credentials

Open StomaSphere.xcodeproj in Xcode. Choose **StomaSphere Demo** and an iOS simulator, then Run. It seeds fictional care logs, supplies, abstract photos and rewards. Demo parent PIN: **246810**. Demo data resets on launch; network providers and notifications are isolated. No Groq key is needed. The normal StomaSphere scheme uses persistent on-device data; physical devices require your own development team.

## Joint walkthrough

- Today/Journal: add, edit and delete food/fluid/output; compare explicit zero with missing output. Inspect flags without interpreting them as a diagnosis.
- Care: count stock, log a change, correct a mistake, inspect separate schedules, change appliance systems and check preserved history.
- Photos: add an abstract illustration, compare two photos, edit metadata, open sharing and cancel.
- Guidance: review offline consent and examples, including high-risk/uncertain responses and symptom overrides. Default examples do not analyze a patient photo. Do not configure live uploads for this review.
- Reports: preview 7/14 days, switch thumbnails/nickname/sample inclusion, inspect one-page output, then cancel sharing.
- Rewards: unlock the demo parent controls, add/edit a prize, redeem tokens, start/stop a timer, background the app to confirm relocking. Care logging never depends on rewards.
- Guides: walk through both constructions; reading a guide must not consume stock or log a change.

## Architecture and data flow

- App/ configures the local container and isolated demo.
- Models/ contains persisted entities. The original eleven entities remain unchanged; Phase 6 adds RewardSettings, RewardPrize and RewardEvent.
- Core/ holds rule functions, source-tagged content, validation, scheduling calculations and report aggregation.
- Services/ handles transactions, files, notifications, Keychain, provider transport and export lifecycles.
- Views/ contains navigation and concise entry/review screens. There are five main tabs.
- Care records stay in the app. Barcode lookup sends a product code to Open Food Facts only after user action. Optional Groq sends one sanitized image and minimized recent output/symptom context only after consent; demo/tests block live use. Explicit system exports create separate copies controlled by the selected destination.
- AI responses pass strict validation and conservative local overrides. No model response establishes health, cancels deterministic concerns or trains on photos.
- Reports read immutable snapshots; source changes block stale sharing. Rewards read care logs and maintain a separate ordered ledger, without changing medical records.

## Reproduce verification

The accepted full run passed **206 tests: 180 unit/integration and 26 UI**, with zero failures/skips, and a clean build with zero compiler warnings/errors. See VERIFICATION.md for exact provenance. These are implementation tests, not clinical validation.

Use `xcrun simctl list devices available` to choose your own simulator; the machine-local UUID in the verification notes is not portable. From this repository:

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.6' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

Use an installed runtime/device name. The actual photo-import test intentionally skips unless the simulator name contains **StomaSphere Phase 3 QA**. For the full count, create a dedicated empty simulator with that name and import only StomaSphereUITests/Fixtures/PickerFixture.jpg, following README.md. Do not point that test at a personal photo library. Ad-hoc simulator signing is needed for the isolated Keychain tests. No packages need installation; Python 3 is only needed if regenerating the already committed Xcode project with Scripts/generate_project.py.

## Decisions and remaining review

All six requested phases are implemented. Rewards are opt-in, cap earning at one food/fluid/output token per day each, and never reward procedures or penalize corrections. The timer is a reminder, not other-app enforcement. Guides use placeholders and require clinician review. Clinical reference ranges, persistence/urgency language and the AI rubric are provisional; 0.85 is an uncalibrated rejection setting, not accuracy. The user confirmed an approved real-patient setup, but the app does not verify institutional/provider arrangements. No real patient data or live AI request was used in development.

Remaining checks include physical camera/permissions, notification delivery/Focus, real export/printing, device Keychain, iOS 17/iPad/large-type/VoiceOver review, provider availability and clinical content review. Existing SwiftData Array<Int> migration diagnostics are documented separately from zero compiler warnings. There is no in-app forgotten-parent-PIN recovery; Keychain items can persist after uninstall.

Record feedback with the screen, reproduction steps, expected/actual behavior and fictional screenshots. Decide clinical wording, usability and device checks together before any distribution or real-data expansion. Keep credentials, patient records/photos, local databases, build outputs and signing files out of Git.

## Repository history

Tags phase-1 through phase-6 import the preserved source snapshots from the original phase archives. They are reconstructed milestone snapshots, not the original granular development history. The latest commit adds this review handoff. The abandoned web registration is not an app implementation and is excluded, as are duplicate ZIP bundles and local hosting metadata. Git history preserves the phase source instead of uploading duplicate archives.
