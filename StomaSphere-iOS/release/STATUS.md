# Release candidate status — 2026-10-29

**Distribution blocked.** This is an engineering candidate, not a clinically approved or signed production release. A clinician is available; their written review has not yet been provided. Separate-device caregiver sync is deferred by the owner.

| Priority | Current result | Remaining requirement |
| --- | --- | --- |
| Complete source / reproducible build | Restored source/assets to Git by anchoring the old `/stomasphere/` ignore rule. Deterministic project generator, verification script and CI added. | Record fresh results below; CI must pass on GitHub. |
| Pediatric content | Unreviewed food teaching, generic output references and pouch instructions excluded from Release. Clinical packet identifies exact remaining warning/schedule/disclosure review. | Clinician-approved replacements/retention decisions and written approval of production-visible content. No clinical approval is claimed. |
| AI scope | AI screens/configuration and provider network calls blocked in Release; scope disclosed in-app. Debug experimental features retained. | Any future enablement needs independent clinical/capability/privacy validation. |
| Functional gaps | Output-photo attachment, explicit frequency with unknown/zero distinction, PDF frequency summary, factual appliance logging regardless of stock. | Automatic caregiver sync deferred; manual exports remain. |
| Privacy / recovery / deletion | Local storage protection, sanitized photos, explicit network/export/loss disclosures, retryable deletion of all model records/photos/temp files/credentials with notification cancellation. | Real-device/keychain/locked-device deletion, third-party/privacy policy and recipient-copy verification. No restorable backup is implemented or promised. |
| Devices / accessibility / distribution | Test plan and evidence gates supplied; fresh simulator and unsigned archive checks recorded below. | Human accessibility review, physical camera/notifications/export/upgrade checks, signed archive/install/TestFlight, support/privacy URLs, age/category and App Store metadata review. |

## Fresh engineering evidence

Verification is in progress. Results will be recorded here after completion; historical 206-test claims are not used as release evidence.

## Human review gates

See [clinical packet](CLINICAL_REVIEW_PACKET.md), [device/distribution plan](DEVICE_AND_DISTRIBUTION.md) and `review.json`. `python3 Scripts/release_gate.py` must fail until the evidence and matching content hash are recorded. No distribution credentials, real patient photos or live AI requests were used during automated checks.

## Scope decisions / limitations

- Release hides placeholder teaching instead of presenting it as approved guidance. This does not complete clinical review of retained warnings, schedules and disclosures.
- Output photo attachments are local only, edited through the output form, and excluded from tissue comparisons, AI and PDF reports.
- Frequency is caregiver-entered pouch emptyings covered by each entry. Previous records remain unknown; journal entry count is not treated as frequency.
- Unknown stock remains unknown. Negative derived stock is shown as a discrepancy to recount; neither condition blocks truthful appliance logs.
- No automatic cloud sync, backup restore, diagnostic or medical accuracy claim is included. PDF/photo exports cannot be recalled or restored as a notebook.
- Local deletion does not promise forensic secure erasure of flash storage or SQLite free pages, or remove copies sent outside the app. Previously transmitted experimental AI data requires recipient/provider handling.
