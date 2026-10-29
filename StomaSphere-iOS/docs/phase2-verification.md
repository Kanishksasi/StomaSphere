# Verification — Phase 2

Verified October 27, 2026 using Xcode 26.6 (17F113), iPhone 16 Pro arm64 Simulator, iOS 18.6. Deployment target remains iOS 17.0. Phase 1's accepted report is preserved in `docs/phase1-verification.md`.

## Results

- **65 tests passed:** 57 unit/integration tests and 8 UI tests; zero failures.
- **Final clean build passed:** zero compiler/build warnings and zero errors.
- App project, Info.plist, and privacy manifest passed `plutil -lint`.
- Final build installed and launched with `-demo`, using only fictional, in-memory records.
- The home care summary was visually checked; preview: `docs/phase2-home.png`. Care screens were exercised by automated UI flows for changes, corrections, deletion, counts, low stock, and system switching.
- No Phase 3–6 implementation is included.

## Phase 2 tests

- Source/review flags, defaults, all allowed interval bounds and rejected values.
- Calendar-day due dates through DST; 24/12/8-hour closed-end spacing.
- Independent wafer/pouch schedules; correct components per system.
- Logging resets due; deleting recomputes it; current-session backdated corrections use their corrected timestamp.
- Unknown stock and negative stock rejection before model mutation; exactly one item consumed.
- Correcting item/time, moving a change across an authoritative count, and restoring stock on deletion.
- Monthly and manual snapshots, same-time revision ordering, no automatic month rollover.
- Low-stock boundary including zero, persistent episodes, restock clearing, subsequent new episodes.
- System switching retains history/stock/intervals while restarting active schedules.
- Additive migration from an actual Phase 1-schema disk store, retaining its tracking data; Phase 2 data survives reopen.
- Notification cancellation preserves Phase 1 IDs; inactive/stale/delivered alerts are cleared.
- Pending/delivered/persisted deduplication, permission denial and authorization errors, retry after partial add failures, disabled/re-enabled care alerts.
- Concurrent refresh serialization and independent demo simulation queues.

## UI flows

The three Phase 2 UI tests verify:
1. One-tap pouch change, correction to wafer, deletion, and restored inventory.
2. Monthly count entry, low-stock banner, depletion to zero, and rejection of another change.
3. Settings system switch to one-piece, correct item/schedule selection, count setup, and whole-unit consumption.

All five Phase 1 UI tests pass: onboarding/food entry, demo barcode prefill, food search, output edit/delete, and sample controls. The sample-controls test additionally verifies that removing samples does not disable offline demo barcode lookup.

## Phase 1 bug fix

Isolated `-demo`/`-uitesting` launches now retain offline barcode lookup even when sample logs are removed. Their logging/care reminder changes are simulated and cannot cancel or replace real device notifications. Normal-launch reminder and product lookup behavior is unchanged. Details: `PHASE2_CHANGES.md`.

## Still needs device/manual review

- Real iPhone lock-screen notification delivery, Focus, permissions/denial/revocation, and a time-zone change. Notification reconciliation is tested through a deterministic client; demo/test launches deliberately simulate delivery.
- Physical camera barcode scanning and live Open Food Facts transport remain the Phase 1 device checks.
- iOS 17 runtime smoke test (minimum target compiles, installed test runtime was 18.6), full iPad/very-large Dynamic Type/VoiceOver review.
- Pediatric/product-specific review of ranges, defaults, overnight closed-end timing, and caregiver wording in `CLINICAL_CONTENT.md`.

## Evidence and reproduction

Successful complete test bundle on this machine:
`build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.27_11-06-51--0500.xcresult`.

Session logs: `/tmp/stomasphere-phase2-verified.log` and `/tmp/stomasphere-phase2-clean-build.log`. Generated build artifacts and test bundles are excluded from the source archive.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=AD2D5C5C-6602-4330-ADE7-681487888F5F,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test

xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=AD2D5C5C-6602-4330-ADE7-681487888F5F,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO clean build
```

Use an available simulator from `xcrun simctl list devices available` if that destination is absent. The shared **StomaSphere Demo** scheme runs the isolated fictional demo without touching the persistent notebook or real notifications.
