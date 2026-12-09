# Development log

## 2026-12-08
- Inventoried repository, local changes, auth/transport/models/views, XcodeGen and IPA packaging.
- Confirmed upstream main equals local HEAD and two successful baseline Actions runs exist.
- Inspected official TDLib, Telegram-iOS, AyuGram, API terms and Apple documentation entry points. Retrieved exact pinned td_api.tl via GitHub connector.
- Found UI/model integration compile blockers, wrong avatar nesting, stale username field, string-int64 decoding loss, outdated reply/photo payloads, search races, history state shared across responses, and silent send failures.
- Reconciled screens, connected basic message operations, added contacts/sessions, corrected protocol handling and source-level status display.
- Disabled legacy retention/status-suppression behavior to match the master brief. Kept existing legacy data until explicit user clearing.
- Added Foundation model regression tests and an Actions step. CI/device validation pending.
- Kept dependency pin, bundle ID, database paths, existing credentials and runner. User explicitly requested no manual API-credential reconfiguration.

## 2026-12-09
- CI run 47968002510 passed 11 protocol model checks and failed iOS compilation on two ambiguous CGFloat.init references in the inherited SVG renderer. Replaced with explicit conversion closures.
- Added typed content constructors with five payload checks, bundled licenses, scene-aware presence, and an optional simulator authorization screenshot step.
- Pinned td_json_client.h confirms authorization updates require an initial request. Added getOption(version) bootstrap, ordered callback delivery and request deadline/duplicate-response regression checks.
