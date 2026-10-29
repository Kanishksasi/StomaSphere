# Phase 6 — optional family extras

All six planned prototype phases are now implemented. Phase 6 adds an opt-in rewards space, a local parent PIN gate, family prizes, a play timer and two pouch how-to walkthroughs. It preserves the existing five tabs and all Phase 1–5 clinical/care/report behavior.

## Rewards and parent controls

Today and Settings link to Little wins. Normal care spaces start with rewards off and no default PIN. A parent creates six digits, enables earning, and chooses family prizes. Demo mode has an explicitly fictional 246810 PIN and seeded prizes/tokens; it uses isolated memory rather than production Keychain.

The first eligible food/fluid/output check-in per local date earns one token each (up to three/day). Rewards sync on opening/foreground, including eligible records collected late; existing IDs at enable/re-enable are excluded. Persisted processed IDs and day/category slots deduplicate awards, even when a medical record is edited later. Pre-enable/future records and normal samples do not earn. Extra logs, quantities, symptoms, photos, appliance procedures and guide completion do not earn. No correction penalties, streaks or health scores are added.

Parent-controlled names/costs and atomic redemption use an append-only, ordered local ledger. Insufficient balance is rejected. Prize editing/archiving preserves redemption snapshots. Pause retains tokens/prizes; it cancels active play time. Every privileged service mutation checks parent authorization; stopping a timer needs no PIN. Care forms do not depend on reward success.

The PIN verifier uses CommonCrypto PBKDF2-HMAC-SHA256 with a random 16-byte salt, 100,000 iterations and a 32-byte digest; comparison traverses the entire digest. Keychain uses WhenUnlockedThisDeviceOnly and no synchronization. Failed secure writes cannot unlock. Five failed guesses pause access for five minutes in durable secure state; sessions expire using monotonic uptime and lock on inactive/background, Done or PIN change. There is no recovery bypass. This is a casual local family gate, not account authentication, adult identity proof or medical-data encryption.

## Timer and guides

A parent starts each timer (1–60 minutes, default 10). Its persisted absolute deadline survives navigation/relaunch. Generic local alerts have their own namespace, deduplication, stale cancellation and late-add checks; demo/tests use memory. Permission/scheduler failure does not discard the timer or any medical data. It is a reminder only, with no embedded game or enforcement over other apps.

Care and Settings link to a source-tagged, six-step guide for each construction. Full screens use scalable placeholder icons, not patient photos or fitting diagrams. Guide content stays in PouchGuideContent.swift with review flags and primary clinical references. Closed-end is not assumed to describe construction. Completion never logs a change or consumes stock. No new treatment, cutting-clearance, wear-time or symptom threshold is introduced.

## Data and earlier-phase changes

RewardSettings, RewardPrize and RewardEvent are additive SwiftData entities; existing eleven entity definitions are unchanged. JSON-encoded processed IDs avoid the legacy Array transformable issue. The parent verifier is separate Keychain state; rewards/timer/prizes stay local and are excluded from care reports. Existing care/rule/provider/notification/report services and entry forms are unchanged. Earlier source changes are limited to schema membership, navigation links, isolated demo seeding, foreground timer reconciliation and the phase label. No earlier behavior bug fix was needed.

See CLINICAL_CONTENT.md for every default/source/review item, README.md for setup/use, and VERIFICATION.md for actual test/build/visual evidence and device-only limits. No real patient data or live API request was used.
