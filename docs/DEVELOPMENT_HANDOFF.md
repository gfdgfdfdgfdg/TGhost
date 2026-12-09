# Development handoff

1. Inspect `git status`, stash list, remote branches, open PRs and latest Actions on both branches. Preserve local work. Fetch fast-forward; don't merge conflicted work blindly; backup.
2. Finish current migration run `48302674782`, inspect `report.json`, concrete failed Bazel target, artifact/log excerpts. Fix only current blocker. Check official pinned rules/source at exact commit; don't bypass checks or simply disable extensions/profiles. `migration/telegram-ios/build_candidate.py` patches external checkout at CI time; local upstream may not exist.
3. If run succeeds, inspect `GHOSTGRAM-upstream-candidate` IPA, not source ZIP. `build_candidate.py` checks `Payload/Telegram.app`, while renamed display name may not rename app directory; verify actual structure. It currently checks `CFBundleIdentifier`, `CFBundleDisplayName`, not ARM64/all resources/entitlements/version; strengthen packaging only after build.
4. Required candidate name `GHOSTGRAM-TelegramBase-12.9.3-ARM64.ipa` or actual upstream version; currently output `GHOSTGRAM-upstream-candidate.ipa`. Candidate bundle `com.testlab.tghost.upstream`, separate from verified `com.testlab.tghost`. Unsigned Sideloadly.
5. Check Xcode 26.6 + macOS 26 + Bazel 8.4.2; upstream pin in `versions.json`; external script pins `bazel`. `build-system/Make/Make.py` patched `bazel_command_line`. `provisioning_profile.bzl` patched only `if not profile_artifact`. `Make.py` `set_disable_provisioning_profiles`, `disable_legacy_signing`, `jobs=3`, `release_arm64`. `--xcodeManagedCodesigning`, no team/fake profile. Build number 100.
6. Keep API configuration private. Current `build_candidate.py` reads `ios/TGhost/App/Secrets.swift`, matching `apiId`, `apiHash`; does not request setup. Source configuration `build-system/template_minimal_development_configuration.json`. No sample credentials. Output lines replace api id/hash with `[REDACTED]`, though secrets are passed to child env/config privately. `@type` no.
7. Apply GHOSTGRAM API/name/icon while preserving `com.testlab.tghost`, existing session data; migration uses separate `com.testlab.tghost.upstream`. No session reset. Keep source copyright/notices. Add `AGENTS.md`, docs, change logs, version tracking. Full source publication if distributed under upstream licenses.
8. Real scenarios: Sideloadly; existing session note TDLib≠Postbox; new phone/code/2FA if no migration; real chats/history; send/receive; photo/video/voice/sticker; profile; groups/channels; calls; multi-account if implemented; reconnect; restart; no secret printing.

## Native baseline fallback

Working verified build 6, not replace. `ios/TGhost`, XcodeGen, TDLib pinned 1.8.71-96f502d3. Build `cd ios; bash scripts/test-models.sh; xcodegen generate; ...` per `BUILD_GUIDE.md`. Bundle `com.testlab.tghost`. Chat bug `@type` `chatPosition` uses `list`, requests use `chat_list`. Don't regress `@extra`, int64 strings, ordering, `order=0`, event reconciliation, loading/error states. Preserve uncommitted local work.

## Hard rules

No reset/clean, no original session/database deletion, no bundle ID change, no paid runners, no hidden telemetry/archive, no privacy bypass/protected content/self-destruct bypass, no fake features, no secrets in output. If access/toolchain/hardware blocked, document exact blocker + continue independent tasks; don't claim results.
