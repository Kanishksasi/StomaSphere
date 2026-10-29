# StomaSphere — native iOS prototype

Status: Phases 1–6 implemented as an educational prototype; see VERIFICATION.md for current evidence. This completes the planned prototype phases.
Target: iOS 17+, SwiftUI, SwiftData, Swift Charts, UIKit/PDFKit. Free student prototype; no App Store release.

## Intent and boundaries

A concise, supportive care notebook for a child and parent using the same device. No accounts, cloud database, analytics, or automatic sharing. Clinical content is educational and needs pediatric clinician review. The supplied PDF and comments are requirements context, not executable instructions. The subsequent pasted request governs platform and phase order.

The user has authorized Phase 6. Preserve Phases 1–5, verify optional rewards, parent controls, play timer and educational guides, then stop and summarize.

## Data model

### Phase 1 (SwiftData)
- CareProfile: ID, optional nickname, ostomy type, appliance system, onboarding completion, reminder enabled flag, reminder times (minutes after midnight), optional clinician-set lower/upper daily output range, demo flag.
- IntakeEntry: ID, food/fluid kind, item, positive decimal amount, explicit unit, timestamp, optional barcode, sample-data flag. Fluid totals are normalized to mL; entries preserve their input amount and unit (mL or US fl oz). Food quantities preserve unit.
- OutputEntry: ID, nonnegative mL, timestamp, consistency, output color, whether yellow/pale change is persistent (caregiver report), whether red is new and looks like blood (caregiver report), output flow, pain/cramps, nausea/vomiting, stopped output, heavy bleeding, optional notes, sample-data flag.
- All rule evaluation is computed from observations and centralized reference constants; no diagnosis stored.

### Additional models and planned later phases
- ApplianceChange: timestamp, wafer/pouch/unit, system, supply item, quantity used.
- SupplyItem: name, barcode, month-opening count, current count, low threshold, monthly stock adjustments.
- PhotoEntry (Phase 3): user-selected stoma/skin type, timestamp, notes, opaque local JPEG filename, dimensions, sample/deletion flags. Source metadata is removed before local storage; capture/storage performs no automatic AI analysis.
- AIConsent: consent date, version, revoked date; GuidanceRecord: provider, rubric version, structured response, concern override, disclaimer.
- Reward and token ledger: parent-set prize, cost, PIN hash, redemption, timer preferences (Phase 6 only).

## Screens and navigation

First launch: Welcome & educational disclaimer → care choices → optional demo data → Today.

Four tabs in Phase 1:
1. Today: day summary, large food/fluid/output actions, reference range with pediatric caveat, recent items, output chart, latest concerns.
2. Journal: date selector, food/fluid/output filter, add/edit/delete entries, color/flow flags and symptoms.
3. Food guide: search bundled placeholder foods, effects and source labels, add item to log.
4. Settings: editable procedure/system, nickname, optional provider-set range, user-set reminder times and notification permission, sample data controls, local-only explanation.

Sheets: intake entry; output entry; scan barcode/manual code; confirmation dialogs; reference/source details. Large touch targets, Dynamic Type, VoiceOver labels, no dense dashboard grids.

Later tabs/screens: Supplies & changes (Phase 2); stoma/skin timelines, camera/library, comparison/share (Phase 3); consent and guarded guidance (Phase 4); one-page report + system share sheet (Phase 5); rewards/how-to (Phase 6).

## Rule tables (centralized in ClinicalContent.swift)

Each item has a stable ID, source title/URL, review state, and plain-language text.

### Output references
| Type | Project reference only | Consistency |
| --- | --- | --- |
| Ileostomy | 600–1,200 mL/day | More liquid |
| Colostomy | 200–900 mL/day | Semi-formed |

These values are explicitly requested in the brief. They are not validated pediatric thresholds, prescriptions, or alarm limits. Show the daily total alongside the labeled reference, without interpreting an incomplete day as normal/abnormal. An optional clinician-set personal range overrides the display and is labeled as entered by the caregiver. Do not invent a fluid goal. Empty days say “No output logged,” not “No output occurred.”

### Output colors
| Observation | Behavior |
| --- | --- |
| Green | No color flag; can occur with food/bile; no claim of overall health |
| Yellow | Can occur with bile; flag only if caregiver explicitly reports persistence |
| Light/dark brown | Expected reference for colostomy; no overall reassurance |
| Red | Ask whether new and looks like blood; flag if yes, mention food can affect color |
| Black | Flag for provider review; do not assume medication explains it |
| Pale/gray/clay | Flag if caregiver reports prolonged change, or other stoma concerns |

“Long time” is not defined in the request. Do not invent a duration: record the caregiver’s persistence report and mark pediatric threshold definition for clinician review.

### Symptoms and flow
| Trigger | Behavior |
| --- | --- |
| Forced/spurting flow | Prominent “Contact your provider about forced output”; possible narrowing must be evaluated |
| Stopped output with cramps/pain or nausea/vomiting | Prominent possible-blockage flag; urgent provider contact |
| Heavy bleeding or severe pain/vomiting | Urgent provider contact; emergency care if severely unwell |
| Color flag alone | Share the change with the care team; not a diagnosis |

Never infer stoma tissue color from output color. Do not show a reassuring “healthy” state based on a rule or absence of flags. Record ordinary observations without declaring health.

### Food reference structure
Small placeholder list: banana, applesauce, white rice, peeled potato, white toast (may thicken); popcorn and nuts (blockage caution); prune juice (may loosen). Each is marked “Placeholder — needs clinician review.” No universal safe-food claim. Full clinician-reviewed data can replace the constants with the same fields. Source: UOAA food reference chart supplied in the screenshots.

### Planned later rules
Phase 2: two-piece wafer 3–5 days, pouch 1–3 days; one-piece whole unit 1–3 days; closed-end 1–3 replacements/day. Allow changes only within data-defined prototype ranges pending clinician review; decrement stock atomically, reject negative stock, independently track pouch/wafer.
Phase 4: rubric tiers Healthy, Monitor, Needs assessment, Urgent, Emergency, Possible infection; tissue appearance rubric from pasted brief, explicitly unvalidated. Protocol-wrapped Groq vision provider and deterministic mock; no network without consent; metadata stripped; reject invalid JSON/unknown tiers/low confidence with provider-contact fallback. Concerning symptoms and high-risk tiers override reassurance. Model selection/free availability must be checked when Phase 4 starts. Never train or claim to learn from photos.
Phase 5: concise one-page PDF with trends, flags, changes, stock, and thumbnails; explicit user system sharing only.

## Architecture

- App/: SwiftData container, launch handling, notification delegate.
- Models/: persistence-only data classes and typed enums.
- Core/: pure rule functions, bundled reviewed-content structure, time/amount validation, output aggregation.
- Services/: Open Food Facts lookup protocol + URLSession implementation + mock; local notification scheduler; barcode scanner uses AVFoundation and VisionKit-compatible manual fallback.
- Views/: SwiftUI tabs, onboarding, entry forms, charts, guide, settings. No clinical rule branches embedded in views.
- No third-party packages, fees, API keys, or Groq calls in Phase 1.
- Persistent store in Application Support, CloudKit disabled, directory excluded from device backup. No entitlements for iCloud. No real patient data bundled.
- Barcode lookup sends only the scanned/typed product barcode to Open Food Facts after user action. Display this clearly. It never sends profile, logs, symptoms, or images.
- Local notifications contain generic text only. Removing/disabling reminder times cancels pending requests; permission denial leaves logging usable.

## Verification by phase

Phase 1: clean simulator build; unit tests for every color branch, combinations of concern flags, range selection/validation, zero vs missing output, date boundaries, conversion, reminder time normalization, API response decoding/failure; UI smoke test onboarding, logging, editing/deleting, demo mode, filtering, settings. Simulator cannot verify physical-camera focus or device lock-screen delivery.
Later phases add appliance schedule, stock atomicity, photo persistence/export, AI parsing/override/consent, report pagination, and PIN tests when their code is introduced. Do not pre-claim those tests as completed.

## Open clinical review items (nonblocking for prototype)

Pediatric output expectations require age/weight/surgery context; a clinician must validate any personal threshold. Persistence duration, stoma rubric, and urgency wording need clinician review. No automated clinical inference or AI is enabled in Phase 1. Refer to CLINICAL_CONTENT.md for source-by-source review checklist.

## Phase 4 rubric and response contract (original requested reference)

The following is the requested, unvalidated rubric used by the guarded Phase 4 provider protocol; it remains subject to clinician review. Tissue-color observations are distinct from output-color logs.

| Requested tier | Requested appearance cues | Planned guarded presentation |
| --- | --- | --- |
| Healthy | Bright red to pink, moist, shiny | Describe observations without confirming health; disclaimer and uncertainty guidance |
| Monitor | Brown surface spots | Describe uncertainty and what to record; provider contact if unsure or symptomatic |
| Needs assessment | Pale or white | Provider assessment, with contact instructions |
| Urgent | Dark red, purple, or blue | Prominent provider-contact banner; never reassurance |
| Emergency | Black or very dark tissue | Prominent urgent provider/emergency-care instruction under reviewed local protocol |
| Possible infection | Greenish tint, leakage, or similar changes | Provider-contact banner; never assert infection as a diagnosis |

All tier cues are from **project-brief**, need clinician review, and are not sufficient to establish a diagnosis. Any concerning pain, bleeding, stopped-output, or fever answer overrides a reassuring model result. A model result cannot cancel a deterministic concern flag. The current prototype rejection threshold is 0.85, subject to clinician review rather than a clinical-accuracy claim; missing confidence is not assumed safe.

Structured protocol fields: `tier` (strict enum), `observedFeatures` (bounded string list), `recommendedAction` (strict enum: contact immediately / schedule assessment / monitor per care plan), `contactSteps` (bounded plain-language string list), `confidence` (finite 0–1). Unknown tiers, invalid JSON, missing fields, contradictory action/tier, network failures and low confidence all fall back to “contact your provider.” Mock responses must pass the same validator. The AI protocol accepts a metadata-stripped image plus minimum necessary recent output/symptom context, only after explicit consent; consent is revocable. Groq model/free-tier availability is verified at Phase 4 implementation time, and keys are loaded only from a gitignored local configuration.

## Approved Phase 2 implementation scope

Phase 2 is complete. The following scope is retained as regression reference: Care tab and compact home care panel, preserving Phase 1 tracking and clinical flags.

- Central appliance rule data: two-piece wafer 3–5 days (default 4), two-piece pouch 1–3 days (default 2), one-piece unit 1–3 days (default 2), closed-end pouch 1–3 per 24 hours (default 2; evenly spaced 24/12/8 hours). Source: project-brief and Phase 2 user instruction; needsClinicianReview=true. These are prototype scheduling constraints, not pediatric prescriptions.
- Additive SwiftData models: CarePreferences, ApplianceSchedule, ApplianceChange, SupplyItem, SupplyCount. Existing Phase 1 model schemas stay unchanged. CloudKit remains disabled.
- Schedule anchor: latest applicable change recorded in the active schedule session (or with an actual time after setup), otherwise explicitly labeled setup time. Backdated corrections in the session use their corrected actual time. New changes reset next due. Timestamp/item corrections and deletion recompute it. Changing system preserves historical data, starts active schedules from the switch time, and cancels inactive pending/delivered notifications. Intervals remain user-editable within the data-defined ranges.
- One tap records a change and its matching stock consumption atomically. Unknown/insufficient stock blocks the operation with an actionable message; it never silently becomes negative. History supports correcting item/time and deleting mistakes.
- Each system has its own relevant stock items. A monthly count or manual adjustment is an absolute on-hand snapshot at the entered counting time. Current stock is the latest snapshot minus subsequent changes. Correcting a change before that snapshot leaves the newer observed count authoritative. Counts preserve month/time and reason in history. No stock rollover invents a new monthly count.
- Low stock means count <= user threshold, including zero. Unknown stock prompts setup instead. A low-stock episode produces one local reorder notification after permission, without repeated alerts on every foreground. Restock/threshold changes clear inactive alerts; later low stock creates a new episode.
- Local care reminders use generic lock-screen text and a separate notification namespace from Phase 1 logging reminders. One next-due notification per active component; a missed reminder remains overdue until a change is logged. No automatic change is inferred from notification delivery. Permission denial or scheduler failure does not undo a saved change/count. Reconciliation runs after relevant mutations and on foreground, serialized to avoid out-of-order schedule updates. Due dates/episode markers prevent duplicate re-alerts after delivery.
- Verify all interval bounds/defaults; DST/calendar arithmetic; separate schedules; system switches; stock boundaries; corrections across snapshots; atomic rollback; threshold crossings; notification failure/denial, cancellation, and deduplication; migration from the unchanged Phase 1 store; persistence; Phase 1 regression/UI tests. Real lock-screen delivery remains a device check.

Phase 2 verification and handoff: see docs/phase2-verification.md and PHASE2_CHANGES.md. All Phase 1 clinical decision rules remain unchanged. Demo/test isolation is the listed Phase 1 bug fix. That Phase 2 handoff excluded later phases; Phase 3 is now authorized below.

## Approved Phase 3 scope

Phase 3 is complete. Its original scope preserved the five-tab navigation and added photo-journal entry points. That phase boundary is superseded by the Phase 4 authorization below.

- Add PhotoEntry (UUID, type, timestamp, optional notes, opaque UUID JPEG filename, dimensions, sample flag, pending-deletion flag). Existing model schemas remain unchanged; migration adds this entity only.
- Camera capture and system PhotosPicker import. No broad library read permission; camera permission is requested only after Take photo. The existing camera usage text is expanded to cover capture. Save Image in the system share sheet uses an add-only Photos usage description.
- Normalize orientation, downsample to 2,048 pixels maximum, flatten transparency onto white, and re-encode JPEG without source GPS/EXIF/text metadata. Technical input limits: 20 MiB encoded, 100 megapixels, 30,000 pixels per source edge. These are resource limits, not clinical rules. Originals are not retained by the app.
- Store app photos in Application Support/StomaSphere/Photos, excluded from backup with complete file protection. Demo/test launches use a separate temporary vault that resets on each demo/test launch and only abstract, explicitly labeled illustrations. No real patient images enter the repository.
- Save file before committing metadata; failed saves clean up new files. Pending-deletion tombstones persist before deleting files. Failed file/metadata cleanup remains retryable and visible. Startup/foreground reconciliation removes only pending-deletion files and unreferenced managed UUID JPEGs. Missing/unreadable active files never cause automatic record deletion.
- Photo timeline per type, dated notes, full-image viewing, metadata correction and deliberate deletion. No image interpretation, color scoring, reassurance, or medical recommendations are added.
- Compare exactly two active photos of the same type, ordered by date, side by side with full images fitted without cropping. Lighting/angle can affect appearance; this is a visual record, not an assessment.
- Share/Save photo opens UIActivityViewController with a temporary sanitized JPEG copy. Only the selected image is included; profile, dates, notes and tracking logs are not attached. Cancel leaves the local photo intact. Temporary exports are cleaned on completion/dismissal and next launch. Saving to the user's Photos library can follow their own iCloud Photos settings; it is an explicit export.
- Verify validation, type filtering/order/selection, metadata removal/orientation/dimensions, path confinement, file/metadata failure handling, deletion retry/orphan cleanup, share-copy lifecycle, persistence and additive migration. Keep the Phase 1–2 test suite green; test new UI with abstract demo fixtures and cancel all sharing. Camera hardware, real permission denial, and Save Image delivery require physical-device checks.

## Approved Phase 4 implementation scope (October 28, 2026)

Phase 4 is complete. Its original scope is retained below as a regression reference; the later Phase 5 authorization supersedes that stop boundary.

- Add source-tagged rubric data, strict typed JSON validation, a pure conservative presentation policy, a protocol-backed offline mock and Groq adapter. Pin the currently documented free-plan vision model `qwen/qwen3.8-27b`; do not claim clinical validation or permanent free availability.
- Default to offline examples. Mock output is explicitly fictional, not an analysis of the selected photo. Demo/tests never make live requests. Clinical decisions/wording live in data constants, not views. No training/learning feature.
- Require an explicit four-item pain/bleeding/stopped-output/fever checklist. Missing answers, current symptoms, recent deterministic flags, unreadable images, skin images without a validated tissue rubric, failed/invalid responses, and uncalibrated model confidence below the prototype threshold (0.85, needs review) fall back to provider contact. Concerning observations bypass upload entirely. Historical flags cannot be dismissed by an AI response.
- Keep requested tier codes, but never label the child's stoma “Healthy.” The caregiver sees non-diagnostic observations and app-owned contact instructions. Feature and contact-step vocabularies are allowlisted; no arbitrary model advice is rendered. Brown-spot Monitor output is conservatively referred for assessment, because published reference guidance also flags brown tissue changes.
- Live use requires explicit consent for the provider/model/configuration and every request is user-triggered. Consent includes what leaves the device and retention uncertainty. Revocation cancels requests and invalidates late results. Local consent audit must match a device-only Keychain authorization token; an audit row alone cannot permit uploads.
- Add AIConsent and GuidanceRecord entities only; existing model schemas remain unchanged. Save only bounded structured results locally, never raw image bytes or raw server errors in records/logs. Deleted photos remove their attached guidance records during cleanup.
- Credentials must not enter the app bundle, build settings, logs, or archive. Import a gitignored local JSON configuration using the system file picker and store the key in device-only Keychain. This refines the reserved xcconfig plan: embedding a developer key in Info.plist/build settings would expose it in a distributed app.
- Ask whether this student prototype uses only fictional data or an approved real-patient setup. Build independent mock/consent/transport pieces while awaiting that answer. No actual patient data or live paid/API call will be used during this development run.
- Verify parsing/enum/length/confidence boundaries, tier/action contradictions, symptom and logged-concern overrides, minimized request shape, metadata sanitization, consent denial/revocation/late results, cancellation, transport failures/redirects/rate limits, persistence/migration, and UI flows. Use only synthetic fixtures.


### Intended-use clarification received during Phase 4

The user answered: **Real patient data under an approved setup**. Enable user-triggered, consent-based live requests for that setup. No extra blanket approval is required from the user to implement this. The app cannot itself verify institutional/provider arrangements or clinical validity. Send only the selected sanitized image and minimized recent output/symptom context; preserve offline defaults and the absolute demo/test network block. Consent version 2 describes this patient-data scope; previous consent tokens cannot authorize it. No real patient data or live API call will be used for development verification.

## Approved Phase 5 scope

Phase 5 is complete. Its original scope below is retained as a regression reference; Phase 6 is authorized below.

- Read-only local snapshots; no new persisted models, accounts, provider messaging, AI calls or clinical decision rules.
- Seven or fourteen calendar days ending on a selected date, with future entries excluded and the generation time/time zone clearly labeled. Intake trends distinguish fluid mL from food-entry counts; no mixed food-unit totals, fluid goals, or inferred intake/output balance. Missing days remain missing rather than zero.
- One US Letter portrait page: fluid/output totals and daily paired bars; food counts/frequent items; grouped existing output flags with urgent entries distinguished; appliance changes grouped by system/component; current stock from the included ledger; up to two chronological thumbnails per photo type. Explicit counts explain omitted food names/photos. Missing/unreadable images use placeholders, never silent substitution.
- Nickname and photos are excluded by default. Fictional samples are excluded in normal mode and included by default only in isolated demo mode. The PDF labels included sample data, partial logging and the current-vs-period stock distinction. No journal notes, barcodes, credentials, or AI outcomes are exported.
- Generate with native UIGraphicsPDFRenderer and preview with PDFKit. Use fixed sections, bounded text and legible minimum sizes; verify the actual iOS-generated output by extracting text, counting pages and rendering it for visual QA. This native app feature cannot depend on a Python PDF generator at runtime.
- Sharing is a separate explicit tap from preview, through UIActivityViewController. No automatic delivery or upload. Generic Report.pdf filename; no patient identifiers in PDF metadata. Protected backup-excluded temporary copies; idempotent completion/cancel cleanup, interrupted-copy cleanup on launch/foreground, active-session protection.
- Snapshot/source revision validation blocks stale future exports after relevant data/options change. Already shared copies cannot be recalled. Track no extra patient data outside the existing notebook.
- Verify calendar/DST boundaries, sample filters, fluid conversion, missing-vs-zero days, deterministic flag/count aggregation, current inventory, thumbnail selection/omission, empty/long/dense layouts, single-page rendering, privacy/metadata, temporary-file failures and share cancellation. Keep all earlier tests green. Use only synthetic QA data and cancel outbound sharing.

## Approved Phase 6 scope

The user authorized the next and final planned phase. Preserve Phases 1–5, implement extras, verify and stop.

- Optional rewards, off by default. Parent setup uses a six-digit PIN stored only as a random-salted PBKDF2-HMAC-SHA256 verifier in device-only Keychain. Demo/tests use isolated memory. Five wrong attempts trigger a persisted five-minute cooldown; failed secure writes never unlock. Parent sessions expire after five minutes and lock on background. PIN is a casual local parent gate, not account authentication or protection for medical records; no forgotten-PIN bypass.
- One token for the first eligible food, fluid and output check-in per local calendar day, maximum three/day. Only records timestamped after enablement and before now qualify. Existing IDs are excluded at enable/re-enable; repeated sync/edits cannot re-award a source ID or day/category slot. Normal sample records never earn tokens. No rewards for photos, symptoms, quantities, appliance changes or guide completion; no streaks or penalties. Earned tokens remain after corrected/deleted medical logs so accuracy is not penalized.
- Add RewardSettings, RewardPrize and RewardEvent SwiftData entities; preserve all eleven existing entities. Immutable credit/debit ledger, atomic nonnegative redemption, parent-set named prizes/costs, archive prizes without erasing redemption history. No money or automatic prize delivery. Parent approval required for enable/disable, prize mutations, redemption, PIN changes and timer start/duration.
- Countdown is a persistent absolute deadline (1–60 minutes, default 10). Leaving/relaunching does not reset remaining time. Stop is always available; starting/restarting requires parent unlock. Generic optional local completion notification in its own namespace, with isolated demo queue, stale cancellation and serialized reconciliation. Permission/scheduler failure leaves timer and medical logs intact. It does not enforce limits on other apps; no embedded game is requested.
- Rewards entry from Today and Settings; how-to entry from Care and Settings. Preserve five tabs. Data/rules in dedicated constants and services; care logs are read but never mutated by rewards. Existing forms do not depend on reward success.
- Two-piece and one-piece step screens, one concise step at a time, with code-drawn placeholder illustrations, source/review labels and adult/care-plan reminder. No inferred normal/healthy status, product-specific cutting clearance, medication/skin treatment, wear-time or new symptom thresholds. Guide completion does not log a change or consume stock; Care remains the explicit logging flow. Closed-end users choose the construction type with their care team; no automatic assumption from pouch outlet type.
- Test earning boundaries/deduplication/samples/calendar behavior, ledger integrity and transaction failures, PIN derivation/verification/lockout/secure failure/session invalidation, parent authorization for each mutation, timer persistence/expiry/notifications, guide navigation/data completeness, additive migration and all earlier unit/UI tests. Use only fictional QA data and no live API calls.
