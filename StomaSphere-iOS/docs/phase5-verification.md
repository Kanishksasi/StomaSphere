# Verification — Phase 5

Verified October 28, 2026 with Xcode 26.6, an iPhone 16 Pro arm64 Simulator running iOS 18.6. Minimum deployment target remains iOS 17.0. Accepted Phase 1–4 evidence is preserved in docs/phase1-verification.md through docs/phase4-verification.md.

## Results

- **Final full regression passed: 170 tests, zero failures and zero skips.** One complete invocation ran 149 unit/integration tests (123 earlier + 26 new) and 21 UI tests (18 earlier + 3 new). The authoritative xcresult summary reports Passed, 170 passed, 0 failed and 0 skipped.
- **Final signed clean build passed with zero compiler/build warnings and zero errors.** The full log was scanned for warning/error diagnostics. The app project, Info.plist and privacy manifest also passed plutil lint.
- Final native PDF fixtures and UI screenshots were re-exported from that successful full run; the latest rendered pages were inspected again after the final text/fixture edits.
- No live Groq call, patient data, paid API operation or outgoing share activity was used. Tests use synthetic records, abstract artwork and intercepted/offline providers. Intermediate development attempts are not claimed as passing.

## New logic coverage

Twenty-six new unit/integration tests cover:

- Default privacy choices; seven/fourteen-day local calendar boundaries; future records; daylight-saving transitions; invalid ranges, amount/unit/kind/flag/stock-threshold rejection.
- mL/US-fluid-ounce conversion; food entries counted without combining unlike units; missing versus explicit zero output.
- Sample filtering across intakes, outputs, changes, counts and photos; historical sample consumption affecting current stock still labels the report.
- Every existing concern-flag group, urgent ordering and distinct flagged/urgent-entry counts; all four appliance system/component groupings.
- Full-ledger current inventory when the chosen period ends earlier; no invented count or threshold; first/latest photo selection with stable ordering, deletion/type/range filtering and explicit omission counts.
- Bounded food/nickname display, distinct long names retained in grouping, control/bidi sanitization; order-independent source fingerprints with newly added future/out-of-period records.
- Empty, dense fourteen-day and fictional illustrated native PDFs; one page, 612 × 792 points, all nine flag labels, top-name/photo omission labels, tiny/large number formatting and generic metadata.
- No notes/barcodes/private default nickname in PDF text or bytes; read-only source storage; missing-photo placeholders without deleting metadata.
- Source edits, additions and photo deletions block stale sharing. Excluded notes do not affect the report fingerprint. Preview/share copies have independent lifetimes; completion/cancel cleanup is idempotent.
- File-write/deletion failure recovery; oversize rejection; backup exclusion; path/symlink confinement; foreground cleanup preserves active copies and unmanaged names.

The original 123 unit/integration tests are retained, including clinical flags, schedules, stock atomicity, notification diffs, photo sanitization/recovery, schema migration, AI parsing/overrides, consent, revocation and the real Keychain round trip with an isolated dummy service. No live network or patient data is needed.

## UI and visual review

Three new UI tests cover privacy defaults and a fourteen-day preview with optional photos, exclusion of fictional samples without changing notebook logs, and opening/cancelling the native PDF share sheet while preserving both preview and notebook. The original 18 UI tests remain unchanged.

An initial targeted run passed preview and share cancellation but missed its first Journal-tab tap. The new report harness now waits for the Journal navigation bar and retries that initial tap only if the expected screen did not appear. No app logic was changed for this harness issue.

The actual native-generated empty, dense and illustrated PDF fixtures were exported from XCTest, checked with pypdf and rendered with Poppler. Each is a single Letter page, with generic Care summary/StomaSphere metadata and no private fixture identifiers. Visual inspection covered text wrapping/clipping, all flag labels, fourteen daily columns, recorded-zero marking, missing-day gaps, top-food omission count, four full-frame thumbnails/placeholders, dates, stock note, footer/disclaimer and page number. Reviewed renders: docs/phase5-report.png, docs/phase5-report-dense.png and docs/phase5-report-empty.png. The deliverable example is output/pdf/StomaSphere-demo-report.pdf, containing synthetic records and abstract illustrations only.

Reviewed native UI screenshots are docs/phase5-preview.png and docs/phase5-share.png. The system activity sheet was cancelled; no Mail, Messages, AirDrop, Files-save or Print operation was selected during testing.

## Earlier-phase preservation

A byte comparison against StomaSphere-Phase4.zip found only four earlier Swift files changed: TodayView/JournalView add report entry points, RootView adds report-temp cleanup during existing foreground reconciliation, and SettingsView updates the phase label. All earlier model, core-rule, service and test Swift sources are identical. No schema entity was added: the eleven-entity SwiftData schema remains unchanged. No earlier-phase behavior bug fix was required.

## Remaining physical-device and clinical checks

- Actual PDF delivery to a chosen recipient, Save to Files, printing/AirPrint, iPad share presentation, locked-device protection and interruption/relaunch under real device conditions. Tests verify local preview/cancel and the file lifecycle; they do not claim successful recipient delivery.
- iOS 17 runtime, iPad, VoiceOver and very large Dynamic Type manual review; simulator testing used iOS 18.6. The fixed report is pinch-zoomable and is not a tagged/accessible PDF certification.
- Clinical review of concise flag labels, incomplete-log explanation, thumbnail sampling and caregiver interpretation. Reports summarize entered records and do not validate medical accuracy or establish health.
- Earlier device/vendor checks remain: notifications/Focus/time-zone changes, physical barcode/photo capture, Save Image, signed-device AI configuration/Keychain, Groq account/model availability and a developer-controlled consent-based synthetic request. No live Groq request or patient upload was used here.

SwiftData still emits the earlier documented reminderMinutes Array<Int> materialization diagnostics during legacy schema fixtures. Assertions verify custom times survive. Simulator launch-measurement/debugger diagnostics are also runtime tooling output, not compiler/build warnings; no original schema was altered to silence them.

## Reproduction

Use the dedicated StomaSphere Phase 3 QA simulator with only the abstract picker fixture; README.md documents fixture setup. The import test skips other simulator names to avoid a personal photo library. Ad-hoc signing is required for the isolated Keychain test; no developer certificate is needed for this simulator identity.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=D65A3CB3-4000-49A7-A900-20BDFD5C0B49,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

Use the same command with `clean build` instead of `test` for the clean build. Generated build/result bundles, local credentials, signing overrides and intermediate PDF QA files are excluded from the source archive.


## Final evidence

Complete successful test bundle on this machine:
`build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.28_20-51-19--0500.xcresult`.

Logs: `/tmp/stomasphere-phase5-final-tests.log` and `/tmp/stomasphere-phase5-clean-build.log`. The final clean build ended with BUILD SUCCEEDED; its warning/error scan returned zero matches. Native PDFs and report UI screenshots were exported from the successful bundle, not a separate mock layout. Build/test bundles are machine-local and excluded from source packaging.
