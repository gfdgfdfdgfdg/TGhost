# Upstream tracking

- Repository `https://github.com/TelegramMessenger/Telegram-iOS`.
- Source pin `20af340d9cd99445d83dc6928cff41c708ef6da7`, official app `12.9.3`, security/source update review required before daily-use release; not latest 13.5 claim.
- Original latest-head preflight `48300655222` evaluated then-latest source needing Xcode 27.1, unavailable on standard runner; `483006...` failed. Compatible first candidate selected official Xcode-26.6 tag/revision `12.9.3`, commit `20af340d...`.
- `migration/telegram-ios/upstream.lock.json`, `versions.json`, `build-system`, `Telegram`, `submodules/TelegramCore`, `submodules/TelegramUI`, `submodules/Postbox`, `submodules/TgVoipWebrtc`, `submodules/TelegramCallsUI`.
- Reuse `TelegramCore`, `TelegramUI`, `Postbox`, calling stack, attachments, profiles, privacy, stories, admin permission checks; don't reimplement. Consult pinned `td_api.tl` only for legacy TDLib; official migration uses Telegram API internal types.
- `build_candidate.py` patches external `rules_apple` `provisioning_profile.bzl`, `Make.py`, `Telegram/BUILD`, icons; track modifications + corresponding source release. Never disable checksums or integrity checks.
- Bazel `8.4.2`; checksum `ce73346274c379f77880db8bd8b9c8569885fe56f19386173760949da9078df0` for Intel Darwin; upstream checksum otherwise for arm64. Script checks `versions["bazel"].split(":")[0] == "8.4.2"`, pins Intel digest. Verify official release asset before changing.
- `.gitmodules` `upstream/Telegram-iOS`, but original checkout has untracked local scaffold; don't checkout migration in original directory; separate worktree.
- Legacy `TDLibFramework 1.8.71-96f502d3`, Bundle `com.testlab.tghost`, database `tgdb`, files `tgfiles`, API config retained on verified baseline. No session transfer assumed.
- Reference sources `Swiftgram`, `Nicegram`, `AyuGram`, Apple docs, Telegram docs; verify authenticity + compatible licenses. No suspicious binaries.
