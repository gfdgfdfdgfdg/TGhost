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



## Build checkpoint — 2026-12-09
Commit ba7f46d1462e9779a72f8885bb885b5a48cb5101 on ghostgram/native-baseline compiled for iPhone, passed protocol model tests, packaged and verified unsigned IPA 0.2.0 build 2. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587 . Artifact: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587/artifacts/16233803219 (13,171,926 bytes ZIP). ZIP SHA256: 2d6b227b048c203b7f57fabfccbf2910f2b33dec26a2e98f97196a7c8fabf714 . Optional simulator screenshot step was still running when artifact was retrieved; no physical-device testing claimed. Local dist/TGhost-unsigned.ipa remains OLD baseline: shell download failed through configured proxy. Download the NEW artifact from GitHub. Fixed Swift optional exclusivity and SVG CGFloat ambiguity; added initial TDLib request, ordered callbacks, unique request correlation and timeouts. Main unchanged. Local git status remains dirty because commits were created remotely through the connector. Full master specification remains incomplete.


## 2026-12-09 — Empty chat-list root cause, 0.2.2 build 6
Confirmed against pinned tdlib/td@96f502d3 td_api.tl: chatPosition has `list`, while loadChats/getChats requests have `chat_list`. Both snapshot and update parsing incorrectly read chat_list, leaving every order zero and hiding fetched chats. Existing tests duplicated that incorrect field. Corrected shared parser and routed updateChatPosition through it; request payloads unchanged. Added raw JSON regression coverage for visible snapshot, live position, archive exclusion and removal. Preserves prior build 5 features, database, sessions and bundle ID. CI validation pending; real account/device verification remains required.


## Verified build — 2026-12-09, 0.2.2 (6)
Code commit 28ec2cce7b310f5cbd916e415e50c6c25b0d6f68 fixes chatPosition.list decoding for initial snapshots and live updates. Protocol tests (including raw JSON regressions), iPhone compilation, packaging and bundle verification passed. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48297668852 . New IPA ZIP: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48297668852/artifacts/16282725436 . ZIP size 14597661; ZIP SHA256 ec887f0e1b8ba0ef9dfb3edfd41b7ad8b8ca46418541f3a0683f00fcf89a71fc . Optional simulator step still running at delivery; no live account/iPhone verification claimed. NEXT: install this build over existing app and verify existing chats, open history, receive/send and archive exclusions. If still empty, inspect in-app chat-list diagnostic without exporting message contents or credentials. Local tracked changes are not committed locally; remote branch holds code and documentation commits. Preserve untracked logs.

