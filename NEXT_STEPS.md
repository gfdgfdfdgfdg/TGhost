# Resume here

1. Read PROJECT_STATE.md and git status before editing. Preserve all prior uncommitted changes. Never reset this checkout to main blindly.
2. Finish current patch validation: compile Foundation model tests and iOS app through existing Actions on an isolated ghostgram/** branch; inspect and repair actual errors. Save exact run URL, SHA and artifact checksum.
3. Run real-device smoke tests: existing session survives update; phone/code/2FA; contact to chat; text send/failure; replies; photo upload/download; old-history pagination; fast search changes; active sessions and cancellation; logout; airplane-mode reconnection.
4. Stabilize shared receive dispatch, request registry/timeouts, account contexts and Keychain migration BEFORE multi-account UI.
5. Implement standard media/profile/chat administration features in testable slices. Complete server-authoritative message permissions and drafts.
6. Only after functional baseline, complete design system, original graphics, accessible motion and opt-in own-data archives.

Do not infer success from a populated UI or successful compilation. Do not rerun credential setup questions: user explicitly asked to use existing configuration. No paid runners. No original session database deletion or bundle identifier change.



## Build checkpoint — 2026-12-09
Commit ba7f46d1462e9779a72f8885bb885b5a48cb5101 on ghostgram/native-baseline compiled for iPhone, passed protocol model tests, packaged and verified unsigned IPA 0.2.0 build 2. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587 . Artifact: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587/artifacts/16233803219 (13,171,926 bytes ZIP). ZIP SHA256: 2d6b227b048c203b7f57fabfccbf2910f2b33dec26a2e98f97196a7c8fabf714 . Optional simulator screenshot step was still running when artifact was retrieved; no physical-device testing claimed. Local dist/TGhost-unsigned.ipa remains OLD baseline: shell download failed through configured proxy. Download the NEW artifact from GitHub. Fixed Swift optional exclusivity and SVG CGFloat ambiguity; added initial TDLib request, ordered callbacks, unique request correlation and timeouts. Main unchanged. Local git status remains dirty because commits were created remotely through the connector. Full master specification remains incomplete.
