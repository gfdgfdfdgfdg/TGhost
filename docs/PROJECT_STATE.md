# Project state

Updated 2026-12-09. Actual repository `gfdgfdfdgfdg/TGhost`. Current working repo `C:\Users\User\TGhost`; separate migration worktree `C:\Users\User\TGhost-migration`. Main working branch `ghostgram/native-baseline`; migration branch `migration/telegram-ios`. Do not discard local untracked migration scaffold in the original checkout or pre-existing backups/stash.

## Verified legacy checkpoint

`ghostgram/native-baseline`, GHOSTGRAM 0.2.2 build 6, Bundle `com.testlab.tghost`, app source commit `28ec2cce7b310f5cbd916e415e50c6c25b0d6f68`; docs checkpoint `09b98308da14ece5a4f1270e428777734ee2dc19`. Actual bug was `chatPosition.list`, not request `chat_list`. `ChatListLogic.mainPosition` reads `list`; `updateChatPosition` uses shared parser. Order/id signed int64 ordering and no-clobber snapshot logic retained.

Run `48297668852`, success for required unsigned IPA checks. Artifact `16282725436` `TGhost-unsigned-ipa`, ZIP size 14,597,661; ZIP SHA-256 `ec887f0e1b8ba0ef9dfb3edfd41b7ad8b8ca46418541f3a0683f00fcf89a71fc`. Protocol regressions + iPhoneOS ARM64 + packaging + bundle verification passed. Optional simulator remains separate/failed earlier; not physical/live verification. IPA `TGhost-unsigned-0.2.1-build5-final` is old; local `dist` old.

## Official Telegram migration

Remote commit `00135debc72e467fb2947cb75c915b79b8fcea3a`. Pinned upstream commit `20af340d9cd99445d83dc6928cff41c708ef6da7`, official Telegram 12.9.3. Source components checked; recursive deps preflight checked on runner. Separate output `GHOSTGRAM-upstream-candidate.ipa`, not a finished client.

- Latest run `48302674782` at `00135de`, in progress at last checkpoint. Required output artifact `GHOSTGRAM-upstream-candidate`, diagnostic `telegram-upstream-preflight`.
- Run `48301855228` at `5902159`, failed analysis `WidgetExtension` no provisioning profile. Run `48301286291`, failed source provisioning checks. Run `48300655222`, failed Xcode requirement on initial pin. See run logs for current failure.
- `483026` changes patched `provisioning_profile.bzl` empty artifact + `disable_legacy_signing`, disabled provisioning profiles; earlier `features=-apple.codesign` insufficient. `versions.json` Bazel Intel checksum pinned externally in script; no checks disabled. API secrets read privately + output redacted; no secret dumping. `ghostgram-build.json` removed in `finally`.
- Branding replacement only `Telegram`→`GHOSTGRAM`, icon replacement; existing app icon source. Name/icon must not falsely claim licensing or complete redesign. Source + binary notice inventory pending.
- No session migration; safe export/import + separate storage verification. Candidate isolated `com.testlab.tghost.upstream`. No physical testing.

## Blocked / incomplete

Full real Telegram feature parity, complete multi-account isolation + Keychain migration, archive/folders, cloud drafts, complete media send/view, profile/admin, privacy detail, calls requiring VoIP/CallKit/APNs + entitlements, stories, Ghost features, full design/motion/assets, memory bounds, live checks. See `docs/FEATURE_MATRIX.md`, `docs/KNOWN_ISSUES.md`.
