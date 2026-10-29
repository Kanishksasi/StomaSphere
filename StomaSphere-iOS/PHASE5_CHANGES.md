# Phase 5 — reports and sharing

The care notebook can now create a concise, one-page PDF for the care team, with native preview and deliberate system sharing. No account, backend, upload path or persisted model was added. Phases 1–4 are preserved; Phase 6 is not implemented.

## User flow

Today has a **Create a care report** link; Journal has **Care report**. Choose 7 or 14 calendar days and an ending date, review inclusion choices, then preview. Photos and nickname default off; fictional samples default off outside the isolated demo. Tap Share to choose the destination. Cancel keeps all notebook data.

The PDF shows logged fluid/output totals and daily bars on the same scale, daily food-entry counts and top food names, all current concern flag groups with distinct flagged/urgent-entry counts, appliance changes grouped by system/component and active-system supplies. Gaps and zero output are explicitly different; partial logs are not a fluid balance. Stocks use the full included ledger as of generation, not the historical period end.

Optional photo thumbnails fit the whole frame and show first/latest of each type with shown/total counts. Up to four thumbnails keep the page concise. Missing files show placeholders and do not erase the photo records. Notes, barcodes, AI outcomes, credentials and source image metadata are excluded. Nicknames/food names are bounded and control/bidi characters removed for the PDF.

## Integrity and cleanup

Immutable value snapshots separate aggregation from SwiftData. A fingerprint of relevant raw source rows, including future/out-of-window additions, is checked before creating each share copy. Relevant edits/deletions require a fresh preview. Reports never modify or delete source rows. There is no new schema migration.

The native UIKit renderer creates one Letter page; PDFKit validates and previews it. Files use generic metadata and Report.pdf names in random, backup-excluded, completely protected temporary folders. Preview and share copies have independent lifetimes. Cleanup is idempotent, preserves active copies and unmanaged paths, rejects symlink/path escapes, and retries abandoned copies on launch/foreground. No sharing activity is automatically selected.

## Rules and limits

ReportContent.swift contains source/review text and all nine existing flag label mappings. ReportRules.swift handles local-calendar boundaries, sample filtering, existing conversion/validation, stock accounting, grouping and first/latest selection. Seven/fourteen days, top-three food names, up to four photos and 8 MiB are presentation/resource choices, not clinical thresholds. Clinical rules remain in their original files.

## Earlier-phase behavior

No Phase 1–4 behavior bugs were found or changed in this phase. Today/Journal receive report entry points; foreground reconciliation adds report-temp cleanup; Settings updates its phase label. Existing notifications, inventory mutations, photos, AI consent/provider logic and model schemas are unchanged. A byte comparison against the accepted Phase 4 source archive confirms only those four earlier SwiftUI files changed; all earlier model/core/service/test Swift files are identical.

Development verification caught and corrected new Phase 5 issues before handoff: Swift actor annotation/compiler complexity, sample labeling for historical stock consumption, and invalid stock-threshold handling. These are new-report implementation corrections, not earlier-phase behavior changes.

See VERIFICATION.md for actual test/build/visual results and remaining physical-device checks. The included sample PDF and screenshots use fictional logs and abstract artwork only.
