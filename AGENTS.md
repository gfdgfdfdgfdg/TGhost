# GHOSTGRAM agent instructions

- Continue existing repositories/worktrees; never recreate, reset, clean, replace main, or delete sessions/data.
- Preserve all local changes and other branches. Back up before risky reconciliation. Never print API ID/HASH, credentials, session contents, conversation contents, or secrets.
- Bundle ID `com.testlab.tghost`. Keep existing `tgdb` / `tgfiles` untouched. No paid runners or services. No fake controls or claims.
- `ghostgram/native-baseline`: verified TDLib GHOSTGRAM **0.2.2 build 6** checkpoint. Build run `48297668852`, artifact `16282725436`, commit `28ec2cce7b310f5cbd916e415e50c6c25b0d6f68`, verified `chatPosition.list`. Physical iPhone/live-account checks pending. Do not rerun legacy builds as evidence of migration.
- `migration/telegram-ios`: official Telegram-iOS reuse migration. Pinned commit `20af340d9cd99445d83dc6928cff41c708ef6da7`, app 12.9.3, Xcode 26.6, macOS 26, Bazel 8.4.2 + pinned Intel checksum, ARM64 unsigned candidate. Candidate identity is `com.testlab.tghost.upstream`, not a verified transparent upgrade. TDLib sessions are not automatically Postbox sessions.
- Official source path in migration worktree `upstream/Telegram-iOS`. Read `migration/telegram-ios/README.md`, `docs/PROJECT_STATE.md`, `docs/DEVELOPMENT_HANDOFF.md`, `docs/FEATURE_MATRIX.md`, `docs/BUILD_INSTRUCTIONS.md`, `docs/UPSTREAM_TRACKING.md`, `docs/KNOWN_ISSUES.md`, `migration/telegram-ios/upstream.lock.json`.
- Current scaffold `migration/telegram-ios/build_candidate.py`; check `preflight.py`. Do not alter integrity checks; don't add profiles/fake certificates. Source/license notices and modified source must be retained; GHOSTGRAM branding/icon/API configuration only after preflight.
- Reuse-first. Focus P0 build, actual errors, authorization/chats, profiles/media/groups/calls, only then Ghost features and redesign. No real iPhone verification claims.
- Build/test after grouped changes. Save verified commit + run + real IPA + SHA-256. Update handoff/docs. No secret material in logs/docs.
