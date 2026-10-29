# Current verification

See [release/STATUS.md](release/STATUS.md) for tests performed against this revision and remaining blockers. Counts and screenshots below are historical prototype evidence and do not verify this release.

---

# Verification — Phase 6

Verified October 28, 2026 with Xcode 26.6, iPhone 16 Pro arm64 Simulator, iOS 18.6. Deployment target remains iOS 17. Historical accepted phase evidence is in docs/phase1-verification.md through docs/phase5-verification.md.

## Results

- **Final complete regression passed: 206 tests, zero failures and zero skips.** One successful invocation ran 180 unit/integration tests (149 earlier + 31 new) and 26 UI tests (21 earlier + 5 new). The authoritative xcresult summary reports Passed, 206 passed, 0 failed, 0 skipped.
- **Final signed clean build passed with zero compiler/build warnings and zero errors.** The complete clean-build log was scanned for warning/error diagnostics. Project, Info.plist and privacy manifest passed plutil lint.
- Final reviewed screenshots were re-exported from that successful full regression bundle. No patient data, real credential, paid API request, live Groq call or outgoing share activity was used.
- Intermediate development attempts are not claimed as fully passing; the new balance accessibility correction and successful retest are described below.

## New logic coverage

Thirty-one new unit/integration tests cover:

- One food/fluid/output token per local date/category, three per day; delayed collection across days and DST; stable source/slot deduplication; baseline exclusions, pre-enable/future dates, normal sample exclusion and isolated sample inclusion; invalid clocks and unknown categories.
- Nonnegative ordered ledger and invalid deltas, prize name/cost/active-count bounds; opt-in, pause/re-enable, medical corrections/deletions, ledger corruption, parent checks for every privileged mutation, archived-prize edits, insufficient/paused redemption and historical title preservation.
- Award/redemption save failures roll back reward work and keep committed medical entries; retry does not double-award. Care forms remain independent of rewards.
- PIN syntax, independent PBKDF2 known-answer vector (cross-checked with Python hashlib), random salt/digest differences, no raw PIN in serialized state, digest-length/rounds validation, confirmation and existing-PIN rejection.
- Persisted fifth-failure cooldown across gate instances; expiry/success reset; monotonic parent session expiry and explicit lock; PIN change and failed secure reads/writes never granting access.
- Actual isolated Keychain round trip with dummy verifier and WhenUnlockedThisDeviceOnly attributes. The production parent/AI namespaces were not accessed by that test.
- Timer bounds, absolute deadline, countdown/expiry and backwards-clock handling; independent namespace, stale cancellation, deduplication, permission denial/failure, add failure/retry and stopping during an awaited add.
- Additive migration from the eleven-entity Phase 5 disk store to fourteen entities. Original profile/custom reminder times, output, schedules, AI consent/result are retained; rewards/prizes/deadline survive reopening.
- Each guide has six distinct, ordered, sourced/review-marked steps; one/two-piece assembly differs, and closed-end does not imply construction.

## New UI coverage and visual review

Five new UI flows cover:

1. First-time PIN setup with rewards still off until a parent explicitly enables them.
2. Wrong PIN rejected, correct PIN accepted, family prize added and redeemed, correct resulting balance, parent screen closed without losing rewards.
3. Parent timer start, visible running countdown, child stop without unlocking, and another parent visit requiring the PIN again.
4. Background/foreground locks parent controls while preserving rewards.
5. Both six-step guides reach completion; wafer/pouch stock remains unchanged.

An initial targeted redemption test verified the actual parent ledger balance was 16 after spending 5 from 21 but failed reading the offscreen balance via a generic Label accessibility node. The new balance label now has an explicit accessible value, and the harness scrolls it into view. The corrected targeted flow passed. This is a new Phase 6 accessibility/test correction, not an earlier-phase behavior change.

Reviewed fictional screenshots: docs/phase6-rewards.png, docs/phase6-parent-controls.png, docs/phase6-play-timer.png and docs/phase6-pouch-guide.png. Visual review checked navigation, parent status, prize names/costs, readable countdown, whole step content, large controls, placeholder labels, source links and scrollable content. No patient data, real PIN, live API call or outgoing share activity was used.

## Earlier-phase preservation

A byte comparison with StomaSphere-Phase5.zip shows earlier core rules, service implementations, medical entry forms, photo/AI/report sources and tests are unchanged. Six earlier Swift files receive only navigation links, the phase label, isolated demo seeding, foreground parent-lock/timer reconciliation and schema membership. In ApplianceModels.swift only CareSchema membership changes; the original eleven entity definitions are identical. No earlier behavior bug fix was needed.

## Remaining checks

- Physical-device parent Keychain across lock/relaunch, actual notification permission denial/revocation/Focus and background alert delivery; simulator tests use intercepted/in-memory notification clients. Timer notifications are generic, local and do not enforce other-app restrictions.
- iOS 17 runtime, iPad layouts/multiple windows, VoiceOver and very large Dynamic Type manual review. The balance has explicit accessibility text; this is not an accessibility certification.
- PIN cooldown uses device wall time; changing the clock can affect it. Session expiry uses monotonic uptime and is not durable across relaunch. The six-digit PIN is a casual local family gate, not medical-data encryption or adult identity proof. There is no in-app recovery; Keychain items can persist after uninstall.
- Caregiver/clinician review of token defaults, motivational effects and guide wording. Placeholder illustrations are not fitting diagrams or personalized teaching. No clinical accuracy/safety claim is made.
- Earlier clinical/device/vendor checks remain: child-specific clinical content, camera/barcode/Photos hardware and permissions, real PDF/photo recipient delivery/printing, and optional consented Groq account/model/retention checks. No live Groq request or real patient upload was used during development.

SwiftData still emits the earlier documented Array<Int> reminderMinutes materialization diagnostics during old-schema fixtures; assertions confirm custom times survive. Those and simulator launch/debugger diagnostics are runtime tooling output, not compiler/build warnings. Existing entity definitions were preserved.

## Reproduction

Use the dedicated StomaSphere Phase 3 QA simulator, whose Photos library contains only the abstract picker fixture; README.md documents setup. The photo-import test skips other device names to avoid personal libraries. Ad-hoc simulator signing enables the isolated real Keychain tests without a developer certificate.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,id=D65A3CB3-4000-49A7-A900-20BDFD5C0B49,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

Use `clean build` instead of `test` for the clean build. Local credentials, signing overrides, generated build/result bundles and intermediate QA files are excluded from the source archive.


## Final evidence

Complete successful test bundle on this machine:
`build/DerivedData/Logs/Test/Test-StomaSphere-2026.10.28_22-45-41--0500.xcresult`.

Logs: `/tmp/stomasphere-phase6-final-tests.log` and `/tmp/stomasphere-phase6-clean-build.log`. The test summary was read with xcresulttool; all 206 passed, none skipped. The clean build ended with BUILD SUCCEEDED; its warning/error scan found zero matches. All four final Phase 6 screenshots came from the successful full run and were inspected again. Generated build/test bundles are machine-local and are excluded from source packaging.
