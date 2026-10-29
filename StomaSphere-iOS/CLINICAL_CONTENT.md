# Current clinical review status

**Pediatric clinical approval is pending.** The owner has a clinician available; no approval has been supplied. Use [release/CLINICAL_REVIEW_PACKET.md](release/CLINICAL_REVIEW_PACKET.md) for the exact handoff and required replacement/review decisions. Release builds exclude unreviewed food teaching, generic output references and pouch how-to screens. Production-visible warnings and appliance schedules still require review, so distribution remains blocked.

The content below is historical documentation, not an endorsement or sign-off.

---

# Clinical content inventory — Phases 1–6

Everything below needs review by a pediatric ostomy clinician before clinical use. The prototype does not diagnose, establish pediatric normal values, or replace a child's care plan. These are traceable project requirements and educational references, not validated pediatric triage rules.

## Editable locations

- `StomaSphere/Core/ClinicalContent.swift`: reference text, enums, source metadata, food placeholders, symptom/flow messages, disclaimer.
- `StomaSphere/Core/CareRules.swift`: deterministic flags and range selection. No rules embedded in views.
- `StomaSphereTests/CareRulesTests.swift`: branch and boundary tests.

## Sources

1. **project-brief**: user-provided four-page `Ostomy App (StomaSphere).pdf`, five comment screenshots, and subsequent phased native-iOS request. The source PDF itself is not bundled because it contains an identifiable patient-related reference image. No real patient photos, names, or records are bundled.
2. **uoaa-food-2022**: [UOAA Food Reference Chart, February 2022](https://www.ostomy.org/wp-content/uploads/2022/02/Food_Reference_Chart_2022-02.pdf). Effects vary by person; excerpted sample entries are placeholders needing pediatric review.
3. **nhs-complications**: [NHS: complications of an ileostomy](https://www.nhs.uk/tests-and-treatments/ileostomy/complications/). Supports seeking advice for dehydration, stopped output, severe symptoms and bleeding; not a locally validated pediatric protocol.
4. **msk-blockage**: [Memorial Sloan Kettering: diet guidelines for an ileostomy](https://www.mskcc.org/cancer-care/patient-education/diet-guidelines-people-ileostomy). Supports urgent provider contact for absent output with pain, cramps, nausea. Adult educational context; no time threshold is transferred into this pediatric prototype.

References were checked October 27, 2026. Source-linked labels are visible in the app.

## Implemented reference inventory

| Content ID / location | Implemented behavior | Source | Review state |
| --- | --- | --- | --- |
| disclaimer | Educational prototype; cannot diagnose; contact provider when uncertain | project-brief | Needs clinician review |
| pediatricCaveat | Project output values are not pediatric goals | Safety interpretation of project-brief | Needs pediatric review |
| ordinaryObservation | Absence of flags does not establish health | project-brief core principles | Needs wording review |
| ileostomy reference | 600–1,200 mL/day; more liquid; yellowish/green with bile | project-brief | Unvalidated for children |
| colostomy reference | 200–900 mL/day; semi-formed; light/dark brown | project-brief | Unvalidated for children |
| provider-set range | Optional lower/upper entered by caregiver; display only, no automatic normal/abnormal result | project-brief, pediatric caveat | Verify entry with child's clinician |
| green | No isolated output-color flag; food/bile may affect color | project-brief | Needs clinician review |
| light/dark brown | No isolated output-color flag; no overall reassurance | project-brief | Needs clinician review |
| yellow | Flag only when caregiver reports persistence | project-brief | Persistence duration undefined |
| red | Flag when caregiver reports new and blood-like; mention food/drink may affect color | project-brief | Needs urgent-vs-routine review |
| black output | Always provider-review flag; do not assume medication explains it | project-brief | Needs clinician review |
| pale/gray/clay | Flag if prolonged or with other stoma concerns | project-brief | Persistence duration undefined |
| forced/spurting | Prominent provider-review message; possible narrowing requires evaluation | screenshot comment / project-brief | Needs clinician review |
| stopped + cramps/pain/nausea/vomiting | Possible blockage, urgent contact; emergency care if severely unwell | msk-blockage, nhs-complications | Needs pediatric/local protocol review |
| heavy bleeding / severe pain or vomiting | Urgent provider contact, emergency care if severely unwell | nhs-complications | Needs pediatric/local protocol review |
| cramps/pain/nausea alone | Provider advice without a blockage diagnosis | nhs-complications | Needs pediatric review |
| stopped alone | Contact care team; symptoms escalate | nhs-complications | No elapsed-hour threshold inferred |
| foodCaveat | No universally safe list, use child's care-team nutrition plan | uoaa-food-2022 + pediatric caveat | Needs clinician review |
| banana, applesauce, white rice, peeled potato, white toast | Placeholder: may thicken output | uoaa-food-2022 | Placeholder; not clinically reviewed |
| popcorn, nuts/seeds | Placeholder: blockage caution | uoaa-food-2022 | Placeholder; not clinically reviewed |
| prune juice | Placeholder: may loosen output | uoaa-food-2022 | Placeholder; not clinically reviewed |

A color report is for **output**, not stoma tissue. A black-output review flag is not the later Phase 4 black-tissue emergency rubric. The app never analyzes photos in Phase 1.

Numerical input limits (0–100,000 mL output; positive intake; optional range upper bound 100,000) are data-integrity limits, not clinical thresholds. No output-volume urgency is inferred. Daily totals are partial and may omit unlogged events. Fluid amounts in US fluid ounces are converted using 29.5735295625 mL per US fl oz, a unit conversion rather than medical guidance.

## Pending review checklist

- [ ] Pediatric range determination by age, weight, surgery, and care plan.
- [ ] Define whether personal ranges should ever support automatic alerts; none currently do.
- [ ] Specify persistence thresholds for yellow/pale output, with escalation context.
- [ ] Review red/black/pale output wording and urgency against local pediatric protocol.
- [ ] Review forced flow, stopped output, bleeding, pain, vomiting, and nausea prompts.
- [ ] Replace placeholder foods with a clinician-approved pediatric reference set; preserve source metadata.
- [ ] Check accessibility, literacy, translations, caregiver interpretation, and emergency language.
- [ ] Review local storage threat model before allowing real patient data in a study.

## Phase 1 baseline and subsequent phases

Phase 2 appliance/supply and Phase 3 photo-journal implementation are documented below. Phase 4 educational guidance is documented below. Phase 5 reports and Phase 6 rewards/PIN/guides are documented below. Phase 4 adds strictly guarded examples and optional consent-based Groq requests. No diagnosis or learning/training feature is enabled; live photo requests require explicit consent.

## Phase 2 inventory — implemented appliance and supplies rules

Editable data: `StomaSphere/Core/ApplianceContent.swift`. Each appliance rule contains its system, component, allowed range, default, `ContentSource`, and explicit `needsClinicianReview = true`. Decisions, dates, stock calculations, and notification diffs are in `ApplianceRules.swift` and `CareNotificationPlanner.swift`; model mutations are in `CareStore.swift`. The original Phase 1 clinical rules are unchanged.

**phase2-brief** means the user's approved Phase 2 instructions, consistent with the supplied project brief. These exact ranges are prototype requirements; they are not independently validated pediatric recommendations. Published wear-time guidance varies; the family must follow the child's ostomy clinician and product instructions. For general context only, [American College of Surgeons ostomy skills](https://www.facs.org/media/ezpms2ye/empty-and-change-pouch.pdf) discusses pouch/barrier changes; it does not validate every prototype range below.

| Rule | Allowed choices | Default | Source | Review flag |
| --- | --- | --- | --- | --- |
| Two-piece wafer | Every 3–5 calendar days | 4 days | phase2-brief | Needs clinician review |
| Two-piece pouch | Every 1–3 calendar days | 2 days | phase2-brief | Needs clinician review |
| One-piece whole unit | Every 1–3 calendar days | 2 days | phase2-brief | Needs clinician review |
| Closed-end pouch | 1–3 changes per 24 hours | Twice daily (12-hour interval) | phase2-brief | Needs clinician review |

Closed-end intervals are evenly spaced elapsed 24, 12, or 8 hours; they are not a child-specific waking-hours plan. Calendar-day intervals preserve the local clock time through daylight-saving changes. Schedule setup is labeled as setup, not as a claimed appliance change. Recording a change resets due from its actual timestamp; corrections recalculate it, including backdated changes recorded in the current schedule session. System changes start new active schedules from the switch time and retain earlier history/stock.

Stock behavior is logistical, not clinical advice:

| Behavior | Source / interpretation |
| --- | --- |
| One matching item consumed per change; whole units consume no separate wafer/pouch | phase2-brief |
| Independent inventory per system/component; inactive inventory retained | phase2-brief implementation choice to avoid mixing different appliances |
| Unknown stock requires an initial count; negative results are rejected before mutation | SPEC.md approved integrity rule |
| Monthly/manual counts are absolute on-hand snapshots at the entered counting time | phase2-brief implementation choice; prevents double counting after stock counts |
| Later counts remain authoritative when an earlier change is corrected/deleted | Inventory accounting rule, not medical guidance |
| No automatic reset or new count at a month boundary | A count must be supplied by the caregiver |
| Low stock at or below a caregiver-set threshold (default 3; editable 0–100,000) | phase2-brief; default is a demo logistics choice, not a clinical threshold |
| One reorder notification per low-stock episode; restock clears it and later low stock creates a new episode | phase2-brief, duplicate-alert prevention |
| One next-due appliance alert; overdue remains visible until a change is recorded | phase2-brief; notification delivery never assumes a change occurred |
| Generic notification text and separate Phase 1/2 namespaces | Local-data/privacy principle |

A 60-second minimum delivery delay for immediate/overdue alerts is a technical scheduling choice, not a clinical waiting recommendation. Device permissions and Focus can suppress notification delivery; home/Care banners remain available. Demo/test mode simulates reminders without altering real device notifications.

### Phase 2 review checklist

- [ ] Approve or replace the allowed intervals/defaults for pediatric use and product-specific wear times.
- [ ] Review evenly spaced closed-end timing, including overnight care and daylight-saving changes.
- [ ] Review setup-time, last-changed, overdue, and system-switch wording with caregivers.
- [ ] Confirm the selected reorder thresholds against actual supply lead times.
- [ ] Confirm the on-hand snapshot/correction accounting is understandable during monthly counts.
- [ ] Verify normal-device notification permissions, denial/revocation, Focus, lock-screen delivery and time-zone changes.

Phase 3 photo journaling and Phase 4 educational guidance are documented below. Phase 5 report behavior is documented below; Phase 6 is documented below.

## Phase 3 — photo journaling, not interpretation

New source-tagged educational text is in `StomaSphere/Core/PhotoContent.swift`; validation/type selection rules are in `PhotoRules` in that file. Source **phase3-brief** is the user's phased request for local stoma/skin photo logs, comparison, and explicit sharing. Existing Phase 1–2 clinical decisions are unchanged.

| Content | Behavior | Review state |
| --- | --- | --- |
| journalNote | A visual record, not an assessment; no images analyzed; share changes/concerns with the child's care team | Educational wording needs clinician review |
| comparisonNote | Lighting, angle and distance affect appearance; side-by-side display does not establish health | Educational wording needs clinician review |
| Photo kind | Caregiver selects Stoma or Surrounding skin; no automated classification | User observation only |
| Date/notes | User-entered date and optional notes; no inferred symptoms, tissue-color score, or normal/abnormal result | No new clinical decision rule |
| Image normalization | Orientation applied, transparency flattened on white, converted to sRGB JPEG, max edge 2,048 pixels | Technical storage policy, not diagnostic processing |
| Image limits | 20 MiB encoded, max 100 megapixels and 30,000-pixel source edges | Resource limits, not clinical thresholds |
| Save/share | Explicit user activity; only sanitized image shared, without journal notes/date/profile | Technical privacy behavior |

Technical references: [Apple PhotosPicker](https://developer.apple.com/documentation/swiftui/view/photospicker(ispresented:selection:matching:preferreditemencoding:photolibrary:)), [Apple Image I/O thumbnail orientation](https://developer.apple.com/documentation/imageio/kcgimagesourcecreatethumbnailwithtransform), [Apple UIActivityViewController](https://developer.apple.com/documentation/uikit/uiactivityviewcontroller), and [Apple Save to Camera Roll activity](https://developer.apple.com/documentation/uikit/uiactivity/activitytype-swift.struct/savetocameraroll). These API references do not validate medical interpretation.

- [ ] Review caregiver wording and photo consistency guidance for pediatric use.
- [ ] Confirm image-derivative quality is suitable for the team's intended record-sharing workflow; no diagnostic-quality claim is made.
- [ ] Verify physical camera permissions, denied access, rotation, and Save Image with real device settings.
- [ ] Review explicit export and the user's Photos/iCloud settings explanation.

No real patient photo is bundled. Demo imagery and the test-import fixture are abstract illustrations marked “not a patient photo.” Phase 4's educational rubric remains unvalidated; implementation is described below.

## Phase 4 — guarded educational guidance

Implemented data and rules: `Core/GuidanceContent.swift` and `Core/GuidanceRules.swift`. All requested tissue-color cues remain **phase4-brief**, unvalidated and `needsClinicianReview = true`. No tier establishes a diagnosis, tissue viability, infection, or overall health. No free-form model advice is displayed. A strict allowlist maps feature/contact-step codes to app-owned language.

Additional references checked October 28, 2026:

- **sickkids-ostomy**: [SickKids ostomy care instructions](https://www.aboutkidshealth.ca/healthaz/gastrointestinal/ostomy-care-instructions/). Supports contacting the care team for changes in stoma coloration and symptoms. No published temperature or timing threshold is imported into this checklist.
- **msk-stoma**: [MSK caring for an ileostomy or colostomy](https://www.mskcc.org/cancer-care/patient-education/caring-for-your-ileostomy-colostomy). Supports immediate provider contact for certain dark/brown/black tissue changes. Adult context; the project’s “brown spots → Monitor” cue is not validated by this source. The implementation does not advise waiting on brown/pale changes: it refers them for provider review.

| Rule | Behavior | Source / review |
| --- | --- | --- |
| Requested Healthy cue | Pink/red and moist/shiny in the model contract; UI says “Visual notes · unverified,” never confirms health | phase4-brief; needs clinician review |
| Monitor cue | Brown surface spots; local policy refers to provider rather than reassuring/endorsing a wait | phase4-brief + conservative handling of msk-stoma; needs review |
| Needs assessment | Pale/white appearance prompts provider contact | phase4-brief, sickkids-ostomy; needs review |
| Urgent / Emergency / Possible infection | Dark red/purple/blue, very dark, or greenish/leakage cues show prominent provider/urgent-help instructions; no diagnosis | phase4-brief; needs pediatric/local-protocol review |
| Symptom checklist | Caregiver-reported pain, bleeding, stopped output or fever overrides AI and bypasses upload | phase4-brief; sickkids-ostomy; no fever threshold invented |
| Recent concerns | Any Phase 1 flag in the last 24 hours blocks reassurance and bypasses upload; urgent flags keep urgency | Existing source-tagged CareRules; unchanged |
| Missing answers | Cannot produce visual reassurance; ask provider when unsure | Conservative prototype rule; needs wording review |
| Surrounding skin | Local provider-contact prompt; no tissue rubric applied to skin images | Scope/integrity rule; a skin rubric needs separate validation |
| Low confidence / unclear image | Below 0.85 or unclear image falls back to provider contact | Technical prototype rejection choice, NOT calibrated confidence or a validated medical threshold |
| Invalid JSON / unknown codes / extra or duplicate keys / contradictory action | No arbitrary text displayed; provider-contact fallback. Recognizable high-risk cues can only escalate | Prototype response-integrity policy |
| Provider failure / cancellation / changed context | No automatic retry; provider-contact fallback or discarded result; image/logs retained | Technical integrity/privacy rules |
| Contact steps | Call the usual care team; describe changes/symptoms/output; share a photo only through their approved channel if requested; urgent/emergency services if team unavailable or severely unwell | phase4-brief, sickkids-ostomy, msk-stoma; local wording needs review |

Recent output is a rolling 24-hour window, with at most 20 detailed entries. Totals/counts and deterministic flags cover the whole window, including entries outside that detail cap. These bounds minimize payloads; they are not clinical thresholds. Source-record revisions invalidate in-flight results, including new entries created after the request's captured time.

The user confirmed real-patient testing under an approved setup. Live Groq requests can send a selected sanitized photo and minimized recent output/symptom context after adult-supervised consent. Names, exact dates, notes, foods and supplies are excluded. Offline examples never analyze the selected photo. Demo/test runs cannot make live calls. Groq’s [service terms](https://console.groq.com/docs/legal/services-agreement), [data controls](https://console.groq.com/docs/your-data), [vision model](https://console.groq.com/docs/vision), and [free-plan limits](https://console.groq.com/docs/rate-limits) were reviewed; they do not validate medical advice or grant permission to process patient data. No actual live/patient request was used in development.

### Phase 4 review checklist

- [ ] Clinician review of every requested tissue-color tier; especially brown spots, skin-vs-stoma distinction, lighting, and limitations of color alone.
- [ ] Clinician review of symptom wording, urgency, contact instructions, literacy and caregiver interpretation.
- [ ] Agree a validated evaluation protocol; 0.85 is only a provisional rejection setting and model confidence is not a medical probability.
- [ ] Review minimum context, provider terms, age requirements, data controls, retention and any patient-data arrangement before considering real uploads. The user confirmed an approved setup; the app does not verify its terms or clinical validity.
- [ ] Test representative, lawfully obtained evaluation images under an approved study; no accuracy or clinical-safety claim is made here.
- [ ] Validate signed-device Keychain, consent denial/revocation, interruptions, and optional synthetic-request behavior with the configured provider account.

Phase 5 reports are implemented as documented below. Phase 6 extras are documented below.


## Phase 5 — concise local care report

Source **phase5-brief** is the user's requested one-page care-team summary and explicit system sharing. Report wording and the complete nine-ID flag label map live in `Core/ReportContent.swift`; pure aggregation is in `Core/ReportRules.swift`. This adds no clinical inference, reference range, fluid goal, or assessment. Original Phase 1–4 rules are unchanged.

| Content / rule | Behavior | Source / review |
| --- | --- | --- |
| Period | Seven or fourteen local calendar days, ending today or earlier; future entries excluded | phase5-brief implementation choice, not a clinical window |
| Intake / output | Logged fluid volume normalized to mL and output volume on the same scale; daily food-entry counts | Existing CareRules conversion; phase5-brief |
| Missing vs zero | Gaps mean no entries; explicit zero output is marked 0; partial logs are not a fluid balance | Existing Phase 1 integrity principle |
| Food names | Top three names by entry count, with remaining-name count; quantities with different food units are never summed | Technical concision choice; no nutritional interpretation |
| Concern flags | All existing flag groups, counts and urgent markers; distinct flagged/urgent entry counts; no health claim from absent flags | Existing ClinicalContent/CareRules; needs clinician review |
| Appliance changes | Period counts by system/component, with last date | Existing ApplianceContent/ApplianceRules; logistical record only |
| Supply status | Active system's stock uses all included counts/changes up to generation time, even for an older report period; low means <= existing user threshold | Existing Phase 2 accounting rules; no new threshold |
| Photo timeline | Optional first/latest thumbnail per type, up to four total; shown/total counts and dates; missing files show placeholders; full frames fitted | phase5-brief; technical page limit, no image analysis |
| Privacy | Photos and nickname default off; fictional samples off except isolated demo; sample-derived stock is labeled too; notes, barcodes, AI outcomes and credentials excluded | Local-data and minimum-export principles |
| Export | Local PDFKit preview, then explicit system activity sheet; generic metadata/file name; protected temporary copies cleaned after closing/foreground | Technical privacy behavior |
| Snapshot integrity | Relevant notebook edits, additions or deletions require regenerating before sharing; no source rows are mutated by reports | Technical integrity behavior |

Technical bounds: one US Letter portrait page (612 × 792 points), maximum 8 MiB PDF, at most two thumbnails per type (600-pixel decoded derivatives), bounded display names, exact existing amount/stock validation. These bounds do not express medical thresholds. The native UIKit renderer is used so on-device generation needs no server or third-party runtime.

- [ ] Review concise flag labels, incomplete-log wording and urgency representation with the clinical team.
- [ ] Confirm that a 7/14-day summary and first/latest thumbnails suit the team's review workflow; full records/photos stay in the notebook.
- [ ] Review caregiver understanding that supply status is current at generation, not historical period end.
- [ ] Verify the chosen recipient/channel and device sharing/printing behavior. An export is a separate copy; StomaSphere cannot recall it or control the selected activity's storage.


## Phase 6 — optional motivation and pouch guide

Editable data: `Core/RewardContent.swift`, `Core/PouchGuideContent.swift`. Logic: `RewardRules`, `RewardStore`, `ParentGate`, `GameTimerNotifications`. Source **phase6-brief** is the user's final-phase rewards/prizes/PIN/timer and two-system guide request. No original clinical rule or medical record is changed.

| Content / rule | Behavior | Source / review |
| --- | --- | --- |
| Optional rewards | Off until a parent enables; care logging always available | phase6-brief implementation choice |
| Token policy | First eligible food/fluid/output check-in per local calendar date: one token each, at most three/day; collected when Rewards opens | Motivational default, not a care quota; caregiver/clinician review needed |
| Boundaries | Existing IDs excluded at enable/re-enable, entries before enable/future entries excluded, normal samples excluded; delayed collection includes eligible past days | Technical integrity choices; no pressure to backfill |
| Deduplication | Persist processed source IDs and earned date/category slots; edits/repeated collection cannot re-award them | Technical integrity choice |
| No incentives for procedures | Extra logs, symptoms, volumes, photos, appliance changes and guide completion earn nothing | Avoid incentives for unnecessary care actions; needs caregiver review |
| Corrections | Earned tokens remain after medical edits/deletions; no streaks/penalties/health score | Motivational choice; never discourage accurate logs |
| Prizes | Parent-set names/costs (1–1,000 tokens, at most 20 active); parent-approved redemption; nonnegative append-only ledger; archive retains history | phase6-brief; logistical bounds, not medical rules |
| PIN | Six ASCII digits, random 128-bit salt, PBKDF2-HMAC-SHA256 (100,000 rounds), device-only Keychain verifier; five failures pause access for five minutes | Technical casual-parent-gate policy; not clinical security certification |
| Parent session | Five minutes of monotonic uptime, locked whenever app leaves active state; every privileged mutation checks again | Technical access policy; no accounts or adult identity verification |
| Timer | Parent starts 1–60 minutes (default 10); persisted elapsed-time deadline; anyone may stop; optional generic local alert; no other-app blocking | phase6-brief; durations are family choices, not recommended screen time |
| Guide | Six concise steps per system, source/review labels and code-drawn placeholders; completion never logs a change or consumes stock | phase6-brief; needs clinician review |

Guide sources checked October 28, 2026:

- **sickkids-pouch-guide**: [SickKids: ostomy care instructions](https://www.aboutkidshealth.ca/ostomy-care-instructions). Pediatric overview for preparation, gentle removal, cleaning, measurement and system assembly. The prototype intentionally does not import that article's numerical wear-time/fit/symptom thresholds or skin-product treatment steps.
- **medline-pouch-guide**: [MedlinePlus: ileostomy — changing your pouch](https://medlineplus.gov/ency/patientinstructions/000072.htm). General reference for hand hygiene, fitting and pouch application. Adult/general context; this is not product-specific pediatric training.

Each guide step carries both source IDs and `needsClinicianReview = true`. Instructions are brief original summaries, with no copied photographs. A generic icon is explicitly labeled a placeholder, not a fitting diagram. An adult/nurse and the child's care plan/product instructions determine the actual procedure. Closed-end describes outlet style; it does not automatically select one- versus two-piece construction. No reassurance or diagnosis is inferred by reading/completing a guide.

- [ ] Review token defaults with caregivers and clinicians; do they support honest logging without pressure or incentives to change care frequency?
- [ ] Review all six guide steps for the child's procedure, product and developmental needs. Replace placeholders with approved teaching assets if appropriate.
- [ ] Confirm guide wording does not imply an independent child should perform care without adult/nurse teaching.
- [ ] Confirm the timer is understood as a reminder, not screen-time enforcement or a clinical recommendation.
- [ ] Review the local parent-gate limitations, including no PIN recovery, device-clock sensitivity of retry cooldown, Keychain persistence after uninstall, shared-device access, accessibility and retention needs.
