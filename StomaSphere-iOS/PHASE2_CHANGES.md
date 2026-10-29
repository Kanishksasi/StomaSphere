# Phase 2 changes

## Added

- Care tab and compact home card with separate last-changed / next-due summaries.
- Central source-tagged appliance interval rules and adjustable schedules for all three systems.
- One-tap change recording, item/time corrections, deletion, and history.
- Per-system supplies, monthly counts, manual adjustments, count history, and user reorder thresholds.
- Atomic current-stock validation and transaction saves; no silent negative stock.
- Local due/reorder notifications with stale-alert cancellation, duplicate prevention, serialized refresh, permission/error recovery, and foreground reconciliation.
- Additive SwiftData models; the original profile/intake/output model schemas are unchanged.
- In-memory Phase 2 demo inventory/change history, and isolated simulated notification queues for demo/test sessions.

## Phase 1 bug fix

**Demo/test isolation:** previously, removing sample food/output entries set the profile's demo flag to false. A later barcode lookup could then use the live product service even during a `-demo` launch. Barcode lookup and the demo indicator now also honor the isolated launch mode. Demo/test logging-reminder changes no longer modify the real device notification queue. Normal launches retain the original lookup/reminder behavior. A regression UI check verifies the sample barcode option remains available after removing samples.

No Phase 1 clinical rules, amounts, conversions, tracking data schemas, entry editing/deletion behavior, or chart calculations changed. Settings now invokes Phase 2 schedule reconciliation when the system changes; Today adds the requested care panel.

## Important choices

- Stock counts represent actual on-hand stock at a specified time. A newer count remains authoritative when an earlier change is corrected. Current-session backdated changes still reset the appliance reminder from their corrected actual time.
- Logging cannot consume unknown/negative stock. A clear message asks the caregiver to count/correct supplies first.
- New systems start schedules from the saved switch time. Inactive history, preferences, and stock are retained.
- Notifications are generic and local. Denial or delivery failure never rolls back an already-saved change/count. Demo/test reminders are simulated and do not touch real alerts.
- No automatic stock rollover, supplier ordering, photo capture, AI, or PDF work is included.

## Phase boundary

Phase 2 only. Stop after verification and summary. Phase 3 is not started.
