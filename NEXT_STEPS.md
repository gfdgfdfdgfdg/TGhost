# Resume here

1. Read PROJECT_STATE.md and git status before editing. Preserve all prior uncommitted changes. Never reset this checkout to main blindly.
2. Finish current patch validation: compile Foundation model tests and iOS app through existing Actions on an isolated ghostgram/** branch; inspect and repair actual errors. Save exact run URL, SHA and artifact checksum.
3. Run real-device smoke tests: existing session + already-existing chats/history survive update; no false “no chats” on network/TDLib errors; phone/code/2FA; contact to chat; text send/failure; drafts across restart/navigation; replies; photo upload/download; old-history pagination without duplicates/loss; fast search changes; active sessions and cancellation; logout; airplane-mode reconnection; responsive iPhone layout/Dynamic Type.
4. Stabilize shared receive dispatch, request registry/timeouts, account contexts and Keychain migration BEFORE multi-account UI.
5. Implement standard media/profile/chat administration features in testable slices. Complete server-authoritative message permissions and drafts.
6. Only after functional baseline, complete design system, original graphics, accessible motion and opt-in own-data archives.

Do not infer success from a populated UI or successful compilation. Do not rerun credential setup questions: user explicitly asked to use existing configuration. No paid runners. No original session database deletion or bundle identifier change.



## Build checkpoint — 2026-12-09
Commit 29a625dab22c5fe56e404fd355215c6dbd344e47 on ghostgram/native-baseline compiled for iPhone, passed protocol model tests, packaged and verified unsigned IPA 0.2.1 build 4. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48202215182 . Artifact: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48202215182/artifacts/16237381431 . IPA SHA256: fa412f34a72318f1d911c55e6b1f8f6ba8f01aa33ef02c61d85620f29e47a434 . ARM64, resources, bundle ID, version and package checks passed; no physical-device testing claimed. Simulator status is separate. Local dist/TGhost-unsigned.ipa is still OLD and was not replaced. Full master specification remains incomplete.


## Verified build — 2026-12-09, 0.2.2 (6)
Code commit 28ec2cce7b310f5cbd916e415e50c6c25b0d6f68 fixes chatPosition.list decoding for initial snapshots and live updates. Protocol tests (including raw JSON regressions), iPhone compilation, packaging and bundle verification passed. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48297668852 . New IPA ZIP: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48297668852/artifacts/16282725436 . ZIP size 14597661; ZIP SHA256 ec887f0e1b8ba0ef9dfb3edfd41b7ad8b8ca46418541f3a0683f00fcf89a71fc . Optional simulator step still running at delivery; no live account/iPhone verification claimed. NEXT: install this build over existing app and verify existing chats, open history, receive/send and archive exclusions. If still empty, inspect in-app chat-list diagnostic without exporting message contents or credentials. Local tracked changes are not committed locally; remote branch holds code and documentation commits. Preserve untracked logs.

