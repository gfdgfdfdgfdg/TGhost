# Resume here

1. Read PROJECT_STATE.md and git status before editing. Preserve all prior uncommitted changes. Never reset this checkout to main blindly.
2. Finish current patch validation: compile Foundation model tests and iOS app through existing Actions on an isolated ghostgram/** branch; inspect and repair actual errors. Save exact run URL, SHA and artifact checksum.
3. Run real-device smoke tests: existing session survives update; phone/code/2FA; contact to chat; text send/failure; replies; photo upload/download; old-history pagination; fast search changes; active sessions and cancellation; logout; airplane-mode reconnection.
4. Stabilize shared receive dispatch, request registry/timeouts, account contexts and Keychain migration BEFORE multi-account UI.
5. Implement standard media/profile/chat administration features in testable slices. Complete server-authoritative message permissions and drafts.
6. Only after functional baseline, complete design system, original graphics, accessible motion and opt-in own-data archives.

Do not infer success from a populated UI or successful compilation. Do not rerun credential setup questions: user explicitly asked to use existing configuration. No paid runners. No original session database deletion or bundle identifier change.
