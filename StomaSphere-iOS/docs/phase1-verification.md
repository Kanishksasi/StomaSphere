# Verification — Phase 1

Verified October 27, 2026 with Xcode 26.6 (17F113), Swift 6.3.3 compiler in Swift 5 language mode. Minimum iOS deployment target: 17.0. Runtime used: iOS 18.6, iPhone 16 Pro, arm64 simulator.

## Results

- Final clean simulator build: **passed**, zero compiler/build warnings and zero errors.
- Complete functional suite: **31 tests passed** (26 unit/integration + 5 UI), zero failures.
- Final small presentation changes after the suite: singular “entry” wording and an explicit zero-volume chart annotation. Rebuilt cleanly and visually checked the demo. Clinical/data logic did not change.
- Normal launch: on-device persistent store initializes; first-launch educational disclaimer is visible.
- Demo launch: fictional sample data opens in an isolated in-memory container; no real patient data used.
- Simulator screenshots inspected for layout and readability: `docs/onboarding.png`, `docs/overview.png`.
- Project file, app Info.plist, privacy manifest: `plutil -lint` passed.

## Coverage

Unit/integration checks cover both requested output references; valid/invalid personal ranges; every color branch and persistence/blood-appearance conditions; forced flow; stopped output with/without symptoms; urgent symptom precedence; isolated cramps/nausea; source metadata; numeric limits; US fl oz conversion; date boundaries and DST; explicit zero vs missing records; local reminder planning/deduplication; SwiftData save/edit/delete and disk-store reopening; labeled sample generation; barcode validation; name preference/fallback; malformed/not-found responses; HTTP 404/429/500 fallback; barcode-only request content; deterministic offline product lookup.

UI flows passed: first-launch onboarding and food entry; demo barcode prefill; food-guide search; output save/edit/delete; sample removal/reload confirmations. The output-edit test found and helped fix the journal’s blank-area hit target. Confirmation tests led to capturing the selected item/action before dismissal so the user’s intended delete or sample action is retained.

## Still requires a physical iPhone / clinical review

- Camera scanning and camera-permission denial on supported physical hardware. Manual entry and offline lookup were exercised in Simulator.
- Actual lock-screen notification delivery, disabled notifications, Focus, and device-specific scheduling behavior. Time normalization/plan creation is unit-tested; delivery depends on iOS permissions/settings.
- A live Open Food Facts lookup with network connectivity; API transport/response behavior is covered with deterministic URLProtocol fixtures, including failure fallback.
- Accessibility with VoiceOver, very large Dynamic Type sizes, and the full range of iPhone/iPad sizes.
- Pediatric clinical review listed in CLINICAL_CONTENT.md. The references are not validated pediatric alert thresholds.
- iOS 17 runtime smoke test (the app compiles with a 17.0 minimum but the installed test runtime was 18.6).

## Commands

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=AD2D5C5C-6602-4330-ADE7-681487888F5F,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO clean build

xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=AD2D5C5C-6602-4330-ADE7-681487888F5F,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

The successful functional result bundle is in `build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.27_09-48-01--0500.xcresult` on the development machine (build artifacts are excluded from the source ZIP). Re-running tests creates a new bundle. Build and test logs for this session are `/tmp/stomasphere-delivery-build.log` and `/tmp/stomasphere-final-pass.log`.

## Phase boundary

Phase 0 and Phase 1 only. No implementation of supplies, photo journaling, AI, PDF sharing, or reward extras is claimed. Their architecture and future verification are in SPEC.md. Stop here before Phase 2, per the user’s instruction.
