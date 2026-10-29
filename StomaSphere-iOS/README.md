# StomaSphere — current release candidate

**Not cleared for patient distribution.** Current scope and evidence are in [release/STATUS.md](release/STATUS.md). Historical Phase 1–6 notes below describe the prototype, including developer-only features; they are not release sign-off.

The supplied logo is used on the home/onboarding screens and app icon. The palette uses navy, deep blue, teal, aqua and cool gray. All app source and assets are tracked, and the project generator is deterministic.

Current additions: explicit pouch-emptying frequency (unknown for older records), optional sanitized output-photo attachments, factual appliance-change logging despite unknown/negative stock, local privacy/recovery disclosures and retryable full-notebook deletion including Keychain credentials. Output attachments stay separate from tissue photos, AI and PDF exports. PDF summaries include logged frequency and unknown-frequency counts.

Release excludes AI guidance/transport, example food advice, generic non-pediatric output reference cards and pouch teaching. Debug builds retain the experimental screens for development only. Separate-device caregiver sync is deferred by the owner; system sharing is manual. There is no restorable notebook backup; loss/uninstall limitations are disclosed in-app.

## Reproduce verification

No external packages or credentials are needed. Use Xcode 26.6 (17F113). From this folder:

```sh
python3 Scripts/generate_project.py
Scripts/verify.sh unit
Scripts/verify.sh ui
Scripts/verify.sh release
Scripts/verify.sh archive
python3 Scripts/release_gate.py
```

The default test destination is iPhone 17 Pro / iOS 26.5. Set `DESTINATION='platform=iOS Simulator,id=YOUR-ID'` for another installed simulator. Set `QA_ARTIFACTS` to a new output directory for reruns because Xcode does not overwrite result bundles. `archive` creates an **unsigned** iOS archive; signed distribution must be verified separately. `release_gate.py` intentionally fails until clinical, physical-device, accessibility, signed-distribution and privacy/metadata evidence is recorded. CI runs Debug unit/UI, Release scope and unsigned archive checks; it does not publish the app.

The system-photo import test requires a dedicated simulator named **StomaSphere Phase 3 QA** and the fictional fixture described below. It skips elsewhere. An output attachment can be captured or chosen through Photos; physical camera permissions still need real-device testing.

---

# Historical prototype notes — Phase 6

**Review together:** start with [REVIEW_GUIDE.md](REVIEW_GUIDE.md) for the stack, architecture, walkthrough, decisions, test setup and distribution review context.

Native, local-only iOS prototype for pediatric ostomy patients and their parents. Built with SwiftUI, SwiftData, Swift Charts, VisionKit, PhotosUI, Image I/O, UserNotifications, UIKit PDF rendering, and PDFKit. No paid packages, backend or StomaSphere accounts. Phases 1–5 are preserved; Phase 6 adds optional family rewards, parent PIN controls, a play timer and pouch how-to guides. Optional Groq guidance retains its separate consent/configuration flow.

## Open and run

1. Open `StomaSphere.xcodeproj` in Xcode 15 or later (verified with Xcode 26.6).
2. Select the **StomaSphere** scheme and an iPhone simulator running iOS 17 or later.
3. Press Run. Read the educational disclaimer and choose ostomy/appliance types.
4. For a repeatable, isolated recording, choose the shared **StomaSphere Demo** scheme and Run. It uses a fresh in-memory care space.
5. Choose **Explore with sample data** for a fictional, recordable demo; choose **Open my care space** for an empty local notebook.

To run on an iPhone, select your development team under Signing & Capabilities. A free Apple ID can provision a development build, subject to Apple's usual device/provisioning limits. Camera barcode scanning needs supported physical hardware; simulator users can enter a barcode manually.

No key is needed for offline examples or demo mode. Optional Groq testing imports a local JSON configuration into device-only Keychain; no key is bundled or loaded from build settings. See the Phase 4 setup below.

## Phase 1 features

- First-launch educational disclaimer, ostomy type, appliance system, optional nickname.
- Food/fluid entries with amount, units, timestamp; edit and delete from Journal.
- Recent-item quick add (prefill, then confirm amount/time).
- Output amount, consistency, output color, flow, symptom checklist, notes, timestamp.
- Centralized color and symptom flags, with prominent possible-blockage/forced-flow prompts.
- Daily totals beside clearly labeled project references; optional provider-set personal range.
- Seven- or fourteen-day output chart. Missing days are distinguished from explicit zero-volume records.
- Searchable, clearly marked placeholder food list with sources/review status.
- Camera/manual food barcode input, Open Food Facts lookup and manual-name fallback; offline lookup in demo mode.
- Daily local logging notifications at user-set times, permission handling, cancellation when disabled.
- Fictional sample controls that retain your own entries.

## Phase 2 features

- **Care** tab and home summaries with last changed / next due in plain language.
- Two-piece wafer (3–5 days) and pouch (1–3 days) schedules; one-piece whole unit (1–3 days); closed-end pouch (1–3 per 24 hours). Defaults: 4 / 2 / 2 days and twice daily, respectively. Adjust only within the source-tagged prototype ranges; all need clinician review.
- One-tap “I changed it” logging; history supports correcting item/time and removing mistakes. Each change consumes the matching stock item once. Unknown or insufficient stock gives an actionable message.
- Monthly on-hand counts, manual adjustments, per-item reorder thresholds, and count history. A newer stock count remains authoritative when correcting an older change. Counts are never silently reset at month boundaries.
- Low-stock banners on Today/Care and one local reorder alert per low-stock episode. Restock clears stale alerts. Separate next-due appliance alerts reset when changes are recorded/corrected/deleted.
- Settings system changes preserve historical stock/entries, start new active schedules, and cancel inactive alerts. Care alerts are independent of Phase 1 food/output reminders.
- Permission denial/scheduling failures leave saved care data intact. Care notifications can be enabled/disabled in **Care → Schedule**. **Allow care notifications** requests iOS permission in a normal launch; iOS Settings controls later denial/revocation.

Read `PHASE2_CHANGES.md` for accounting choices and the single Phase 1 demo-isolation bug fix. Photo journaling, optional AI guidance and PDF reports are described below.

## Phase 3 features

Open **Today → Stoma & skin photos** or the camera icon in **Journal**.

- Take a photo (camera permission requested only on tap), choose an image through the system Photos picker, or use an abstract demo illustration in demo mode.
- Stoma and Skin timelines have dates, optional notes, full-image viewing, and editable type/date/notes. Save stays in the navigation bar while the keyboard is open.
- **Compare** selects exactly two photos from one timeline and displays them side by side in date order, without cropping. Open either photo for its full view. Deleting or moving a compared photo safely invalidates the pair.
- **Save or share photo** opens the system activity sheet; choose **Save Image**, Files, or your intended sharing activity. No transfer happens just by opening the sheet. Only that image is included, without profile/logs/notes/dates.
- Camera photos use capture time; imported images default to entry time. Set the actual photo date when needed. Source EXIF dates are not copied.
- Photos are normalized to upright sRGB JPEGs, up to 2,048 pixels, with source GPS/EXIF/text metadata removed. Originals are not retained. Input limit: 20 MiB, 100 megapixels, 30,000 pixels per edge. These are resource limits, not clinical thresholds.
- Files are local, excluded from backup, and use iOS complete file protection. Explicit deletion removes the entry and file; interrupted cleanup is retryable. Missing/unreadable photos do not erase journal metadata.

This is a visual notebook, not an assessment. No diagnosis or image-learning feature is implemented. Phase 4 guidance is described below. Saving to your Photos library is an explicit export and can follow your own iCloud Photos settings. The system picker may download a selected cloud-only asset according to those settings; StomaSphere has no cloud photo store.

## Storage and privacy

The SwiftData store is in the app's Application Support/StomaSphere directory, with CloudKit explicitly disabled and the directory excluded from device backup. No analytics, app account, or remote notebook database is configured. Optional live guidance sends the consented photo/context to Groq, whose data policies apply. Uninstalling removes local notebook files; iOS Keychain items may persist. Remove AI configuration in Settings before uninstalling if you want the stored key deleted. Device passcode and access controls still matter; use fictional data for demonstrations.

The Phase 1 product lookup is an explicitly requested network feature. Only a product barcode is sent to Open Food Facts; that service will also see ordinary network metadata such as IP address. Product lookup sends no care profile, health logs, symptoms, or images. Optional Phase 4 guidance separately sends a sanitized photo and limited output/symptom context after consent. Public product data is supplied by [Open Food Facts](https://world.openfoodfacts.org), subject to its [terms and attribution](https://world.openfoodfacts.org/terms-of-use), including ODbL database terms. A product match is not clinical dietary advice.

The barcode scanner does not save/upload images. The separate Phase 3 capture/import flow saves sanitized photos in Application Support/StomaSphere/Photos. Photo metadata stays in SwiftData; temporary share copies are cleaned after completion/dismissal and on a later foreground if interrupted. Notification content is generic and contains no health details.

## Demo and UI testing

Add `-demo` to the scheme's launch arguments to use a fresh, **in-memory** sample care space on every launch. It does not touch the persistent notebook. `-uitesting` selects an empty in-memory store for isolated onboarding tests. `-demo -uitesting` gives an isolated demo launch.

The in-app Phase 1 sample controls operate on food/fluid/output entries in the persistent notebook: only entries explicitly marked `isSample` are removed. Samples are labeled in the journal and included in chart/totals until removed. The Demo scheme additionally seeds clearly labeled fictional supply counts/change history and four abstract photo illustrations. Demo photos use a temporary vault reset on each demo launch; normal photo data is untouched. Demo/test mode uses simulated reminder queues and cannot modify real device notifications; it retains offline barcode lookup even after removing sample logs.

## Build and tests

No dependencies to install.

```sh
xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.6,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- build

xcodebuild -project StomaSphere.xcodeproj -scheme StomaSphere \
  -destination 'platform=iOS Simulator,name=iPhone 16 Pro,OS=18.6,arch=arm64' \
  -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=YES CODE_SIGN_IDENTITY=- test
```

Choose an available destination with `xcrun simctl list devices available` when the example simulator is not installed. Tests cover Phase 1 rules, amounts, dates and product lookup; Phase 2 schedules, stock, notifications and migration; Phase 3 image sanitization, file/metadata recovery, permissions, selection/comparison and persistence; Phase 4 guarded parsing/consent/provider logic; Phase 5 aggregation, PDF geometry/privacy, file cleanup and stale snapshots; and Phase 6 reward accounting, PIN/Keychain/session rules, timer recovery/notifications, additive migration and UI flows. See `VERIFICATION.md` for the actual run and any device-only checks still needed.

## Clinical content

Read `CLINICAL_CONTENT.md` before demonstrating. Phase 1 clinical references remain in `StomaSphere/Core/ClinicalContent.swift` and `CareRules.swift`. Phase 2 appliance ranges/defaults/source/review flags are in `ApplianceContent.swift`; date, stock, and notification rules are in `ApplianceRules.swift` and `CareNotificationPlanner.swift`. This is an educational prototype, not medical advice or a validated pediatric medical device. No “normal/healthy” conclusion is inferred from the absence of flags.

## Phase boundary

All six planned prototype phases are implemented. This delivery stops after Phase 6 verification. See PHASE6_CHANGES.md and VERIFICATION.md.

## Isolated photo-import UI test setup

The import test refuses to run on a simulator whose name does not contain **StomaSphere Phase 3 QA**. Use a new dedicated simulator with no personal images; the test selects the first asset in that controlled library. The fixture is an abstract illustration labeled “not a patient photo.”

The QA device created for this delivery is `D65A3CB3-4000-49A7-A900-20BDFD5C0B49` (iPhone 16 Pro, iOS 18.6). To reproduce import setup on an equivalent fresh device, copy the fixture to `/private/tmp` before calling `simctl addmedia`; Photos services may not read a protected Desktop path directly:

```sh
cp StomaSphereUITests/Fixtures/PickerFixture.jpg /private/tmp/stomasphere-picker-fixture.jpg
xcrun simctl addmedia <dedicated-simulator-id> /private/tmp/stomasphere-picker-fixture.jpg
```

Run the test command above with the dedicated simulator as destination. On other devices the photo-import UI test is skipped explicitly; all other tests remain runnable. No test shares an image externally or saves it to the user's personal Photos library. `VERIFICATION.md` records actual tested paths and physical-device limits.


## Phase 4 — educational photo guidance

Open a photo, then **Get guidance**. Answer the four current-symptom questions. A reported symptom or recent output concern shows app-owned provider-contact instructions without requesting image analysis. Unknown answers cannot produce a reassuring result. Surrounding-skin photos receive local contact guidance because the requested tissue-color rubric is not a validated skin rubric.

**Offline example** is the default. Review the short permission screen, then choose **Show offline example**. The selected photo is not analyzed; fixed scenarios show how the guarded interface behaves. The requested “Healthy” code is never presented as a health conclusion. High-risk categories/cues override reassuring categories and low confidence. Brown/pale changes are referred for care-team review. All contact instructions come from reviewed-location constants, not arbitrary model text. Confidence is an uncalibrated prototype rejection signal, not an accuracy/risk score.

### Optional Groq setup

You confirmed that real-patient testing will take place under an approved setup. A live request can send one selected stoma photo plus a minimized rolling 24-hour output summary, up to 20 detailed entries, their flags and current symptom answers. No names, exact dates, notes, food logs or supplies are included. Images are sanitized again immediately before transmission; visible identifying details are not automatically removed. All demo/UI-test launches stay offline even if configuration exists. No live call or patient upload was used to develop or test this delivery.

1. On your own machine, copy `Config/LocalAI.json.example` to **Config/LocalAI.json** (ignored by git and source packaging). Fill in your own Groq key locally. Do not paste a key into chat or commit it.
2. Use the normal **StomaSphere** scheme. For your first connection check, use a fictional care space and create a photo with **Use demo illustration**; patient images must be authorized under your approved setup. The Demo scheme deliberately cannot make live requests.
3. Open **Settings → AI guidance & privacy → Import local JSON configuration** using the system Files picker. The app stores the imported credential in Keychain with `WhenUnlockedThisDeviceOnly`; the source file remains your responsibility. It is not copied into the app bundle.
4. Open the selected photo → **Get guidance** → **Groq vision**. An adult authorized for the approved setup reviews and accepts the Groq disclosure before **Send photo to Groq** becomes available. Current symptoms/recent concern flags bypass the upload and show local care-team contact instructions instead.
5. Revoke consent or remove configuration in AI settings. Revocation removes the durable authorization token first, cancels pending work, and rejects late responses. It cannot recall data already sent. Configuration replacement requires fresh consent. Delete local result history separately, or delete a photo to remove its attached result records.

Groq’s vision/rate-limit documentation was checked October 28, 2026 and lists `qwen/qwen3.8-27b` on the free plan; actual account limits and availability can change. The app never retries a rate-limited request automatically. Review [Groq vision docs](https://console.groq.com/docs/vision), [limits](https://console.groq.com/docs/rate-limits), [data controls](https://console.groq.com/docs/your-data), and [service terms](https://console.groq.com/docs/legal/services-agreement). Metadata removal does not make an image anonymous or authorize patient-data processing. Your approved provider/research arrangement, account settings and clinician review remain your responsibility; this app cannot verify them or establish clinical validity.

### Current technology stack

| Layer | Implementation |
| --- | --- |
| Platform / interface | iOS 17+, Swift 5 mode, SwiftUI, Observation |
| Local records | SwiftData, CloudKit disabled, backup-excluded application store |
| Camera / photos | AVFoundation, VisionKit, PhotosUI, UIKit capture/share sheet, Image I/O normalization |
| Charts / reminders | Swift Charts, UserNotifications |
| Reports / sharing | UIKit UIGraphicsPDFRenderer, PDFKit preview, native UIActivityViewController |
| AI abstraction | One GuidanceProvider protocol; deterministic mock; Groq vision HTTP adapter |
| Networking | Foundation URLSession; fixed HTTPS endpoint, ephemeral cache-free session, redirects refused |
| Credentials / consent | Security Keychain (device-only), matching local SwiftData consent audit |
| Rewards / parent gate | SwiftData token ledger/prizes/timer; CommonCrypto PBKDF2-HMAC-SHA256 PIN verifier in separate device-only Keychain service |
| Testing / build | XCTest unit/integration tests, XCUITest UI flows, Xcode; no third-party packages |
| Backend / accounts | None; no analytics or automatic remote sync |


## Phase 5 — care report

Open **Today → Create a care report**, or **Journal → Care report**. Choose 7 or 14 calendar days and the ending date. The report includes logged fluid/output trends and totals, food-entry counts/top names, all existing concern flags, appliance changes, current active-system supplies and optional photo thumbnails. Missing logs differ from explicit zero output; no fluid goal or health assessment is inferred.

**Preview report** creates one page locally. Photos, nickname and fictional samples default off in a normal notebook; only fictional samples default on in the isolated Demo scheme. Notes, barcodes, credentials and AI results never enter the report. The photo timeline shows first/latest per type, with shown/total counts; unavailable files use placeholders. Stock is explicitly current as of generation, even when the report period ends earlier.

Inspect the preview, then tap **Share** and choose your intended activity or cancel. Opening the sheet does not send the report. If relevant notebook records changed since preview, close it and create a fresh one before sharing. Preview/share copies have generic names and protected temporary storage. Completion/dismissal removes app copies; interrupted cleanup retries on foreground. Selected export destinations can store or sync their own copies, outside this app's control.

`output/pdf/StomaSphere-demo-report.pdf` is an actual native-renderer example containing only fictional logs and abstract illustrations. It is generated by the PDF fixture test, not a substitute hand-designed document. Report rules, renderer/file lifecycle, privacy/staleness and native preview/cancel flows have dedicated tests; current counts and reviewed screenshots are in VERIFICATION.md.


## Phase 6 — optional family extras

Open **Today → Little wins & play timer**, or the same link in Settings. Rewards start off in a normal notebook. **Parent controls** creates a six-digit PIN on first use; then choose **Enable rewards**. Keep that PIN somewhere safe: there is no in-app recovery or bypass. Parent controls lock when the app leaves active state, after five minutes, when Done closes them, and after changing the PIN. Five wrong attempts trigger a persisted five-minute cooldown. This is a casual family gate, not a lock for medical records or proof of adulthood. The salted, iterated verifier is device-only Keychain data; Keychain items can survive uninstall.

The first eligible food, fluid and output record per date earns one token each, up to three/day. Tokens update when Rewards opens, including eligible previous days since setup. Existing records at enable/re-enable, pre-enable backdates, future records and normal samples earn none. Processed source IDs and date/category slots prevent repeated awards after edits or collection. Extra logs, symptoms, amounts, photos and appliance changes earn nothing. Corrections/deletions never remove earned tokens. There are no streaks, penalties or health scores.

Parents add/edit family prizes and token costs, archive prizes, and approve redemption. Costs are 1–1,000 tokens, with at most 20 active prizes. Redemption is an atomic local debit; it cannot spend more than the balance. Earlier prize names/costs remain in the ledger after edits/archive. Nothing is bought, ordered or sent; the parent arranges the prize. Pausing rewards keeps existing tokens/prizes and stops the timer; re-enabling excludes records already present.

Parents start a **1–60 minute** play timer (default 10), and anyone may stop it. The deadline is persisted: leaving/relaunching does not grant more time. Optional local completion alerts have generic text and a separate notification namespace. Denied notification permission or a scheduling failure leaves the timer visible in Rewards. This does not block games/other apps, set device Screen Time, or recommend a child's screen-time allowance. A device-clock change can affect the deadline/cooldown; ask a parent to restart if needed.

Demo launches seed fictional rewards and prizes and display the **demo-only PIN 246810**. This known PIN is not created in normal launches. All demo/test parent credentials and timer notifications use memory, separate from real Keychain and notification queues. The timer is not an embedded game.

Open **Care → Pouch how-to** or **Settings → Pouch how-to** for six short steps for either system. Your saved construction is labeled; closed-end users choose construction with their care team. Steps have source/review links and placeholder illustrations. Follow the child's ostomy nurse, care plan and product instructions; this is not personalized procedure training. Completing a guide never creates a change log or decrements stock. Actual changes are still recorded explicitly in Care.

New entities: RewardSettings, RewardPrize and RewardEvent; the eleven existing entities are unchanged. A Phase 5 disk-store migration and reward/timer persistence test cover the additive fourteen-entity schema. Rewards are read-only consumers of care logs and do not enter care PDF exports. No account, backend, analytics or new outgoing data path was introduced.
