# Phase 3 changes

## Added

- Stoma/skin photo journal reachable from Today and Journal without adding a sixth tab.
- Camera capture after a user-requested permission check; system PhotosPicker import with access to selected images only.
- Separate timelines, dated notes, full-image viewing, metadata correction, and deliberate deletion.
- Two-photo comparison within the same type, in chronological order, fitted without cropping.
- Save/share through the native activity sheet; only the selected image is included. No profile, notes, dates, or logs are attached.
- Local, backup-excluded JPEG vault and temporary export copies with iOS complete file protection. Demo/test files use a separate temporary vault; seeded images are clearly labeled abstract illustrations.
- Orientation normalization, bounded resizing, and removal of source GPS/EXIF/comments before storage; export is sanitized again.
- Persisted deletion tombstones, orphan reconciliation, retryable cleanup, and recovery paths for save/file failures. Missing files do not erase metadata.
- Additive PhotoEntry entity; original Phase 1–2 model schemas and rules remain unchanged.

## Important choices

A photo's date is entered by the user. Camera captures reset the default to capture time; imports default to the form's entry time and can be corrected. Source EXIF dates/locations are not copied into metadata. Notes are optional, with a 1,000-character limit.

Stored/exported images are sRGB JPEG derivatives, up to 2,048 pixels on the longest edge. Technical input limits are 20 MiB, 100 megapixels, and 30,000 pixels per source edge. These resource limits are not clinical thresholds. Source originals are not retained by the app.

Save Image in the system share sheet exports to the user's Photos library, which may sync through their own Photos settings. Other destinations receive a copy only after a user chooses an activity. Cancelling keeps the app's original. Copies already saved/shared elsewhere are independent of deleting the journal entry.

File cleanup runs after deletion, on journal entry, and on foreground. A failed deletion cleanup remains hidden from the active timeline but is retained as a pending-deletion record for retry. Unreadable active images remain represented in the journal. Export cleanup protects active share sessions and removes interrupted copies later.

## Earlier-phase behavior

No Phase 1–2 clinical rules, stock calculations, appliance schedules, notification behavior, or tracking data were changed. Entry points and the onboarding/privacy wording now describe the new explicit photo export capability. Settings displays Phase 3 status. No additional earlier-phase app bug fix was needed. The existing appliance UI test now waits for the correction menu and retries an ignored presentation tap; app behavior is unchanged. Photo UI tests require the seeded asset and recognize either casing of the system share-sheet close label.

## Phase boundary

Phase 3 only. No image interpretation, AI request, AI consent, diagnosis, training/learning, or provider messaging is implemented. Phase 4 is not started.
