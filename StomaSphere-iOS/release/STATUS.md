# Release candidate status — 2026-11-17

**Distribution blocked.** This is an engineering candidate, not a clinically approved or signed production release. A clinician is available; their written review has not yet been provided. Separate-device caregiver sync is deferred by the owner.

| Priority | Current result | Remaining requirement |
| --- | --- | --- |
| Complete source / reproducible build | Restored source/assets to Git by anchoring the old `/stomasphere/` ignore rule. Deterministic project generator, verification script and CI added. | Record fresh results below; CI must pass on GitHub. |
| Pediatric content | Release includes categorized foods, preparation labels, source links and caregiver-entered food rules. Generic output references and pouch instructions are restricted to Debug. | Written clinical review of retained warnings, schedules, food content and rule-comparison wording. |
| AI scope | Meal photos use on-device Apple Vision food-name suggestions with caregiver confirmation. Groq tissue guidance and its network calls are restricted to Debug. | Physical-iPhone recognition evidence, mixed-meal evaluation and clinical review of user-facing claims. |
| Functional scope | Weekly/monthly goals, a sample-free monthly care calendar, categorized foods, meal photos, recorded food rules, output photos and manual exports are implemented. | Automatic caregiver sync is deferred. Direct clinician messaging and uploads are absent. |
| Privacy / recovery / deletion | Local storage protection, sanitized photos, explicit network/export/loss disclosures, retryable deletion of all model records/photos/temp files/credentials with notification cancellation. | Real-device/keychain/locked-device deletion, third-party/privacy policy and recipient-copy verification. No restorable backup is implemented or promised. |
| Devices / accessibility / distribution | Test plan and evidence gates supplied; fresh simulator and unsigned archive checks recorded below. | Human accessibility review, physical camera/notifications/export/upgrade checks, signed archive/install/TestFlight, support/privacy URLs, age/category and App Store metadata review. |

## Fresh engineering evidence

The November 17 audit of commit `57e91e7` recorded 194 passing Debug unit tests with the opt-in recognition benchmark skipped. The targeted Release run recorded 64 passes and two UI automation failures. Both failed flows passed in an isolated replay after correcting keyboard dismissal and stepper targeting. Output-photo import, persistence and removal also passed after updating the Photos picker interaction and scrolling the removal control into view. The unsigned arm64 device archive built successfully.

Apple Vision revision 2 returned the expected food first on 40 of 48 public, labeled single-food images and in the first three suggestions on 44 of 48. These measurements ran on macOS. The simulator inference engine could not execute that benchmark, and physical-iPhone accuracy is pending.

GitHub Actions run [44139181967](https://github.com/Kanishksasi/StomaSphere/actions/runs/44139181967) failed before execution because a hosted macOS Arm64 runner was unavailable. The workflow now uses one macOS 26 Intel runner for sequential unit/UI/Release/archive checks, seeds a dedicated fictional-photo library, and supports manual reruns. The two corrected UI interactions and shared Photos-picker helper are committed with this update. The Release job covers the calendar, foods and meal-photo flows. Test execution has a per-test time limit to bound simulator hangs.

A fresh local Debug unit rerun passed 194 tests with one opt-in benchmark skipped. The first local UI rerun encountered simulator accessibility timeouts. Current CI execution and artifacts provide the status of the pushed revision.

The six corrected photo/food/output/deletion UI paths passed local replays. Broader Debug UI testing also exposed number-pad dismissal and offscreen-control issues in the supply, symptom and tissue-photo tests, and a duplicate accessibility match in the reward confirmation. Supply counts now have a keyboard Done control, and those tests scroll the relevant controls into view. All seven additionally affected tests passed targeted reruns after correction, including consent revocation and history deletion.

A development signing identity and paired iPhone were detected locally. A signed archive attempt failed because Xcode has no authenticated account for that team and no provisioning profile for `edu.stomasphere.prototype`. Add the owner's Apple Developer account and confirm the registered production bundle ID before repeating device installation and distribution checks.

## Human review gates

See [clinical packet](CLINICAL_REVIEW_PACKET.md), [device/distribution plan](DEVICE_AND_DISTRIBUTION.md) and `review.json`. `python3 Scripts/release_gate.py` must fail until the evidence and matching content hash are recorded. No distribution credentials, real patient photos or live AI requests were used during automated checks.

## Scope decisions / limitations

- Clinical review is pending for all production-visible food content, warnings, schedules and disclosures.
- Output photo attachments are local only, edited through the output form, and excluded from tissue comparisons, AI and PDF reports.
- Frequency is caregiver-entered pouch emptyings covered by each entry. Previous records remain unknown; journal entry count is not treated as frequency.
- Unknown stock remains unknown. Negative derived stock is shown as a discrepancy to recount; neither condition blocks truthful appliance logs.
- No automatic cloud sync, backup restore, diagnostic or medical accuracy claim is included. PDF/photo exports cannot be recalled or restored as a notebook.
- Local deletion does not promise forensic secure erasure of flash storage or SQLite free pages, or remove copies sent outside the app. Previously transmitted experimental AI data requires recipient/provider handling.
