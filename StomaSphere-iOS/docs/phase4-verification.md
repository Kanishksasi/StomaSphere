# Verification — Phase 4

Verified October 28, 2026 with Xcode 26.6, iPhone 16 Pro arm64 Simulator, iOS 18.6. Minimum deployment target is iOS 17.0. Historical reports are in docs/phase1-verification.md, docs/phase2-verification.md, and docs/phase3-verification.md.

## Results

- **Final complete regression passed: 141 tests, zero failures and zero skips.** This includes 123 unit/integration tests (85 earlier + 38 Phase 4) and 18 UI tests (13 earlier + 5 Phase 4). The final invocation ended with `TEST SUCCEEDED`.
- The real Keychain round-trip test passed with local ad-hoc simulator signing, using an isolated randomized test service and dummy credentials. It verified WhenUnlockedThisDeviceOnly protection, persistence across adapter instances, deletion, and idempotence. No production credential namespace was accessed by that test.
- **Final signed clean build passed: zero compiler/build warnings and zero errors.** App project, Info.plist and privacy manifest passed `plutil -lint`.
- Reviewed previews: docs/phase4-consent.png, docs/phase4-offline-example.png, docs/phase4-high-risk-example.png and docs/phase4-symptom-override.png. All show fictional demo state only.
- No live Groq call, paid API operation, patient image, or real patient record was used. Network transport tests use URLProtocol interception; UI demos use the offline provider.

## Phase 4 logic coverage

- All six requested rubric tiers, source/review metadata, no Healthy health-conclusion title, and app-owned contact steps.
- Each symptom override, every missing-answer branch, logged review/urgent flags, and no stoma tissue rubric applied to skin photos.
- Confidence boundaries including 0.85, unclear images, high-risk cues overriding contradictory tiers/actions or uncertainty, conservative handling of pale/brown appearances, and suppression of reassuring features.
- Strict JSON parsing: exact keys, enum/feature/step allowlists, missing/unknown/extra/duplicate keys (including escaped duplicates), Boolean/string/out-of-range confidence, invalid/malformed/oversized data, array limits/duplicates, markdown wrappers and action contradictions.
- Consent audit without authorization cannot upload; scopes/version/configuration binding; replacement/revocation; failed SQL or Keychain authorization writes; independent revocation of the audit when secure deletion fails.
- Unconsented requests and isolated demo mode cannot call the live provider; consented normal-mode requests use the selected photo and minimized context. Symptoms, logged concerns and skin scope bypass upload even without consent. Offline mocks consume only generated illustration bytes.
- Payload shape, fixed endpoint, metadata removal at the transport boundary, no private fields/key in the body, envelope parsing/refusal/truncation/size bounds, HTTP/rate-limit/redirect failures, no application retry, and refusal to forward credentials across redirects.
- Late responses after revocation, cancellation, photo deletion/type changes or new output records are discarded. In-flight validation compares source revisions, not merely the older captured time window.
- Failed result saves keep the photo and do not claim a saved record; history deletion preserves photos/consent; deleting a photo removes its attached guidance records.
- Additive migration from the nine-entity Phase 3 disk store to the eleven-entity schema preserves photos/files, intake/output, schedules and custom reminder times. Consent/outcomes survive reopen with their matching authorization token.

## UI coverage

Five new flows: decline then accept offline permission, clearly labeled example with disclaimer, symptom-triggered local contact without consent or AI, revocation/history deletion blocking subsequent requests, high-risk example without reassuring features, and uncertainty fallback (the decline/example path is one test).

The initial new UI harness tapped the center of the long switch label and attempted Allow before the switch was on, leaving the sheet open. The helper was changed to tap the visible switch and wait for Allow to become enabled and the consent sheet to dismiss. The app correctly blocked the request during that failure. A further wait for decline-sheet dismissal and guarded retry of an ignored switch tap stabilized reopening. The final full run passed all five new flows.

The original 13 UI flows are retained for onboarding, food/barcode/output, sample controls, appliance/stock/system changes, capture fallback/import, photo editing/deletion/comparison and cancelled sharing. The actual photo-picker import test runs only on the dedicated StomaSphere Phase 3 QA device, whose library contains the abstract test fixture; it skips elsewhere to avoid opening a personal photo library.

## Limits still requiring review

- The user confirmed real-patient testing under an approved setup, so live requests are enabled behind consent/configuration. The app does not verify that arrangement or clinical validity. The rubric and 0.85 confidence rejection setting are unvalidated; tests verify software behavior, not clinical accuracy or safety.
- Actual Groq account/model availability, plan limits, retention/ZDR settings, and a consent-based synthetic request need a developer-controlled account check. No claim of an actual successful vendor response is made.
- Physical-device JSON import, Keychain across device lock/relaunch, revocation during a real slow request, actual camera/HEIC capture and Save Image/recipient delivery.
- iOS 17 runtime, iPad, VoiceOver and very large Dynamic Type manual review; simulator testing used iOS 18.6.
- Earlier device/clinical checks remain: notifications/Focus/time-zone changes, physical barcode capture and live product lookup, and pediatric review of all original content.

SwiftData still emits the previously documented Array<Int> reminderMinutes materialization diagnostics during legacy schema fixtures. Assertions verify custom times survive. Those are iOS runtime diagnostics, not compiler/build warnings; earlier schemas were preserved.

## Reproduction

Keychain testing needs a signed simulator app. No developer certificate is required for the local ad-hoc simulator identity; physical-device builds use your own development team.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=D65A3CB3-4000-49A7-A900-20BDFD5C0B49,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

The isolated simulator and abstract import fixture setup are documented in README.md. Generated build/test bundles, local credentials and signing overrides are excluded from the source archive.


## Final evidence

Complete successful test bundle on this machine:
`build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.28_19-18-40--0500.xcresult`.

Logs: `/tmp/stomasphere-phase4-final-tests.log` and `/tmp/stomasphere-phase4-clean-build.log`. The clean-build log was scanned for `warning:` and `error:`; neither occurred. Intermediate development runs are not claimed as passing. The source archive contains the verified sources and reviewed screenshots, not generated test/build bundles.

Clean-build command uses the test command above with `clean build` instead of `test`.
