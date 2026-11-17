# Pediatric clinical review — approval pending

Prepared 2026-10-29. The owner confirms a clinician is available. No clinician has reviewed or approved this revision in this chat. This packet is a review handoff, not a clinical sign-off. Do not distribute for patient use until the reviewer completes the release gate.

## First-release scope

A caregiver notebook: factual food/fluid/output entries, explicit pouch-emptying counts, optional output-photo attachments, stoma/skin photo journaling, supplies/change history, local reminders, PDF summaries and optional family rewards. No diagnosis, image assessment, food recommendation, automatic health conclusion or live AI processing is included in Release builds. Automatic separate-device sharing is deferred by the owner; explicit system export remains available. The existing food-effect examples, generic output references and pouch teaching screens remain developer-only until reviewed and replaced with approved pediatric material.

## Material requiring a pediatric ostomy clinician's decision

| Material | Exact source | Review required |
| --- | --- | --- |
| Whole-food catalog | `StomaSphere/Core/WholeFoodCatalog.swift`, `StomaSphere/Views/FoodGuideView.swift` | Review the food names, preparation descriptions and care-plan wording. The catalog prefills food logs and links to two pediatric handouts. Any future dietary recommendations require age and surgery criteria, exclusions, source editions and a review date. |
| Meal photos and recorded food rules | `StomaSphere/Core/MealRecognition.swift`, `StomaSphere/Models/MealModels.swift`, `StomaSphere/Views/MealPhotoForm.swift` | Review how users confirm names, preparation, ingredients and portions. Verify the wording for a rule match, a mismatch and missing information. Vision suggests names on the device. The food check compares caregiver-entered details against the recorded instructions. |
| Output references | `ClinicalContent.outputReference`, `CareRules.outputRange`, `Views/TodayView.swift` | Generic values 600–1200 and 200–900 mL/day are NOT pediatric goals and are hidden in Release. Approve whether any default reference is appropriate; approve wording for caregiver-entered care-team ranges. |
| Warning behavior | `ClinicalContent.colors`, `forced`, `blockage`, `urgent`, `symptoms`, `stopped`; `Core/CareRules.swift` | Review every color, symptom combination, escalation severity, persistence question and scenario where no warning appears. Ensure missing information never reassures. Confirm local contact / emergency wording and whether wording should differ by surgery/age. |
| Appliance schedules | `Core/ApplianceContent.swift`, `ApplianceRules.swift`, `Views/CareForms.swift` | Existing project intervals/defaults are unvalidated. Approve or replace ranges, defaults, source and caregiver setup. Reminders must never imply waiting despite leakage, pain or an earlier care-plan indication. |
| Pouch teaching | `Core/PouchGuideContent.swift`, `Views/PouchGuideView.swift` | Developer-only. Replace/review each step and product-specific caveat before enabling. |
| Photos / comparisons | `Core/PhotoContent.swift`, output attachment wording in `Views/EntryForms.swift` | Approve neutral observational language and confirm photos never imply a diagnosis. Output photos are kept separate from tissue photos and PDF reports. |
| Reports | `Core/ReportContent.swift`, `Services/ReportRenderer.swift` | Review concern labels, incomplete totals, explicitly unknown frequency, caregiver-entered details, supply discrepancies and current-concern disclaimers. |
| Rewards and play timer | `Core/RewardContent.swift` | Review pediatric appropriateness, no incentives to fabricate logs, no health score, and parent controls. |
| Onboarding and disclosures | `Views/RootView.swift`, `SettingsView.swift`, `PrivacyView.swift` | Review medical claims, limitations, care-team reminders and comprehension by the intended caregiver audience. |
| Experimental AI | `Core/GuidanceContent.swift`, `GuidanceRules.swift` | Excluded from first production version. Any future release needs separate prospective validation, subgroup/error analysis, pediatric ethics/privacy review and evidence supporting every claim. Developer mock tests are not clinical validation. |

Existing external citations (references for the clinician to assess; no pediatric endorsement inferred):

- [UOAA food chart](https://www.ostomy.org/wp-content/uploads/2022/02/Food_Reference_Chart_2022-02.pdf)
- [NHS ileostomy complications](https://www.nhs.uk/tests-and-treatments/ileostomy/complications/)
- [MSK ileostomy diet education](https://www.mskcc.org/cancer-care/patient-education/diet-guidelines-people-ileostomy)

## Required written review

Record reviewer name, credentials, clinical role, intended ages/surgeries, exclusions, authoritative source editions, exact requested edits, unresolved risks and an explicit approve/reject decision. Exercise representative normal/unknown/urgent scenarios using fictional data. Review the full UI, not only the constants. Do not mark clinical approval complete while any production-visible project-brief medical rule lacks an approved replacement or explicit approval to retain it.

After approved edits are implemented and reviewed, run `python3 Scripts/release_gate.py --content-hash`. Record that hash, reviewer/date and a repository-relative written evidence file in `release/review.json`. Re-review after content changes; the gate invalidates stale content approvals. Re-enabling excluded features requires a new review and fresh tests.
