# Phase 4 changes

## Added

- Get guidance from a saved photo, with four explicit current-symptom answers.
- A fixed offline-example provider, used by default and in every isolated demo/UI test. Its response is clearly an example and never assesses the selected journal photo.
- Central source-tagged tissue rubric, strict JSON schema/enum/vocabulary validation, conservative outcomes, and app-owned contact instructions. No arbitrary model text or treatment advice is rendered.
- Symptom, recent-output and skin-scope guardrails that bypass uploads. High-risk tiers/cues cannot produce reassurance, even with a contradictory tier/action or low confidence. Unclear/invalid/low-confidence results fall back to provider contact.
- Explicit provider/configuration-scoped consent, local audit records plus device-only Keychain authorization. Decline prevents a request. Revocation attempts both stores, cancels pending work and invalidates late results.
- Optional Groq vision adapter for the documented qwen/qwen3.8-27b model, behind one protocol. Fixed HTTPS endpoint, ephemeral networking, no cookies/cache, redirect refusal, bounded response parsing, generic errors and no automatic retry.
- Gitignored local JSON credential import into device-only Keychain; no key in the source, bundle, build settings, logs, or result records.
- Additive AIConsent and GuidanceRecord entities. Photo deletion removes its associated records; history can be deleted without deleting photos or other logs.
- In-flight source-revision checks include newly created output records after the captured request time, not only the old 24-hour window.

## Current prototype boundary and intended use

You confirmed real-patient testing under an approved setup. Live requests are therefore enabled after explicit adult-supervised consent, with one sanitized selected photo, minimized recent output (24-hour summary and at most 20 details/flags), and current symptom answers. No names, exact dates, notes, foods or supplies are sent. Concerning symptoms/flags and skin photos bypass uploads and show local provider-contact guidance. No real patient data, paid request or actual vendor API call was used during development. Demo/test mode cannot load saved credentials or network through the live provider.

Offline examples work without configuration. Journal photos remain local unless the user explicitly requests live guidance or uses save/share. The requested Healthy code is retained only in the protocol/rubric, not shown as a health conclusion. Brown/pale changes are referred to the provider, and skin photos do not use stoma tissue-color rules. Model confidence is uncalibrated; the 0.85 cutoff is a provisional technical rejection policy, not a validated medical threshold.

The original reserved xcconfig key plan was refined to avoid embedding a developer secret in an app bundle. The ignored LocalAI.json file is imported using the system picker, then the app stores its credential in WhenUnlockedThisDeviceOnly Keychain. Local source-file handling remains the developer's responsibility.

## Earlier phases

No Phase 1 clinical rules, stock calculations, schedules or notifications were changed. Existing model definitions are unchanged; the schema adds two entities. Photo privacy wording now says nothing is analyzed automatically; a photo's explicit delete also cleans its new guidance records. Existing capture, editing, comparison and export functions remain available.

No additional earlier-phase logic bug fix was needed. The new stale-response protection and signed Keychain checks were developed and tested in this phase.

## Stop point

Phase 4 educational prototype only. Phase 5 PDF reports, Phase 6 rewards/guides, clinical validation and automated treatment/diagnosis are not implemented.
