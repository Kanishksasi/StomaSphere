# Verification — Phase 3

Verified October 27, 2026 with Xcode 26.6 (17F113), iPhone 16 Pro arm64 Simulator, iOS 18.6. Minimum deployment target remains iOS 17.0. Prior reports are preserved in `docs/phase1-verification.md` and `docs/phase2-verification.md`.

## Results

- **98 distinct tests have passing results:** 85 unit/integration tests and 13 UI scenarios, across full regression runs and targeted reruns. No import test was skipped on the dedicated simulator.
- The latest full regression passed 85/85 unit/integration and 11/13 UI tests. The two UI harness failures were corrected, and the final targeted rerun passed 2/2 with zero failures. This is an aggregate result, not a claim of one completely green full-suite invocation.
- **Final clean build passed** (`BUILD SUCCEEDED`): zero compiler/build warnings and zero errors. The clean-build log was checked for `warning:` and `error:`.

- App project, Info.plist, and privacy manifest pass `plutil -lint`.
- Photo previews were visually reviewed: `docs/phase3-timeline.png`, `docs/phase3-comparison.png`, `docs/phase3-share.png`, and `docs/phase3-import.png`. The native sheet offers Save Image and Save to Files. Comparison shows full images side by side without cropping.
- All bundled and screenshot images are abstract test/demo illustrations, labeled as such. No patient images or data are bundled.
- No Phase 4–6 implementation is included. No additional Phase 1–2 logic bug fix was required. The appliance correction UI test now waits for menu presentation and retries an ignored opening tap.

## New unit and integration coverage

28 Phase 3 tests cover:

- Finite, nonfuture dates; optional trimmed notes; the 1,000-character boundary and Unicode.
- Timeline type filtering, deterministic ordering, exclusion of pending deletion, same-type comparison of exactly two active photos, and maximum selection size.
- Canonical opaque filenames, path confinement, symlink rejection, and backup exclusion.
- Source GPS/EXIF camera model/comments removed from the stored JPEG; physical orientation normalization, aspect ratio, 2,048-pixel downsampling, and malformed/oversized input rejection.
- File/metadata save ordering and rollback, failed/partial writes, failed deletions, persistent deletion tombstones and retry after final metadata failure.
- Orphan cleanup that preserves active files and unmanaged names; missing photos retain journal metadata; metadata editing validates before mutation and rolls back on failure.
- Sanitized image-only share copies with a generic filename; idempotent cleanup and interrupted-session cleanup that preserves active shares.
- Abstract demo seeding; camera unavailable/denied/allowed decisions and no permission request when unavailable.
- Additive migration from the unchanged eight-entity Phase 2 disk schema to the nine-entity schema, plus photo persistence on reopening. Existing intake/output and custom reminder times are preserved.

The 57 earlier unit/integration tests remain unchanged and exercise Phase 1 clinical/amount/date/product behavior and Phase 2 stock, schedule and notification rules.

## UI coverage

Five new UI flows exercise:

1. Camera-unavailable fallback, Skin selection, creation with notes, automatic matching timeline, metadata editing, and confirmed deletion.
2. Exactly two photos compared side by side.
3. Deleting a photo from comparison returns to a safe state rather than using a deleted model.
4. Native share-sheet opening and cancellation while keeping the local photo.
5. Actual system PhotosPicker import of a seeded abstract JPEG, followed by notes, save and detail viewing.

All eight earlier UI flows are retained (with presentation synchronization added to appliance correction): onboarding/food entry, demo barcode, food search, output edit/delete, sample controls, appliance correction/deletion, monthly stock/zero guard, and appliance-system switching.

The import test runs only on the dedicated **StomaSphere Phase 3 QA** simulator, whose library contains only the supplied abstract fixture. It skips explicitly elsewhere. No test exports to the user's Photos library or delivers to a third party. During an earlier full run, Apple's picker stalled at `PUPickerUnavailableView` / “Loading…”. Its fallback to an unrelated form cell was removed; the test now requires the seeded image. The isolated simulator was restarted, and actual import passed. A later full run passed all 85 unit/integration tests and 11 of 13 UI tests, but exposed an ignored appliance-menu presentation tap and a system share-sheet button whose label was lowercase “close” instead of “Close”. Test synchronization and the case-insensitive/native-identifier lookup were corrected; no app change was needed. Both affected cases passed the final targeted rerun (2/2, zero failures). This report does not claim that the earlier full runs passed.

SwiftData's iOS 18.6 runtime printed `Array<Int>` materialization diagnostics during legacy migration fixtures. Assertions confirm the existing reminder array, including custom values, survives migration. These are runtime diagnostics, not compiler/build warnings; earlier model schemas were preserved.

## Still needs physical-device or manual review

- Actual iPhone camera capture, denied/revoked permission, rotated/HEIC source photos, and behavior while the device is locked.
- Save Image delivery and add-only Photos permission, Save to Files delivery, and recipient-app sharing. The native share sheet was inspected and cancelled; no outbound delivery was claimed.
- iOS 17 smoke test (the minimum target compiles; installed test runtime was 18.6), iPad popover review, very large Dynamic Type, and VoiceOver review.
- Existing Phase 1–2 checks remain: actual lock-screen notification delivery/Focus/time-zone changes, physical barcode capture and live product lookup, and pediatric clinical-content review.

## Reproduction and evidence

Result bundles on this machine:

- Latest full regression: `build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.27_14-30-59--0500.xcresult` (85 unit/integration pass; 11/13 UI pass).
- Final corrected UI rerun: `build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.27_14-45-21--0500.xcresult` (2/2 pass, `TEST SUCCEEDED`).

Logs: `/tmp/stomasphere-phase3-verified.log`, `/tmp/stomasphere-phase3-targeted.log`, and `/tmp/stomasphere-phase3-clean-build.log`. Reviewed screenshots preserve the earlier successful five-photo-flow run; generated test bundles may be pruned by Xcode.

Read `README.md` for dedicated-simulator setup and abstract library fixture seeding. Use the shared **StomaSphere Demo** scheme for an isolated, fictional notebook with simulated reminders and a temporary photo vault. Normal app data is not used by tests or demo launches.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=D65A3CB3-4000-49A7-A900-20BDFD5C0B49,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test

xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=D65A3CB3-4000-49A7-A900-20BDFD5C0B49,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO clean build
```

Build artifacts, test bundles, simulator files and local signing overrides are excluded from the source archive.
