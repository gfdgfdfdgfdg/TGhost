# Build instructions

## Verified legacy baseline

```powershell
cd C:\Users\User\TGhost\ios
bash scripts/test-models.sh   # on macOS with Swift
xcodegen generate
# Release iPhoneOS arm64, unsigned; see root BUILD_GUIDE.md
```

Artifact verification must check `Payload/TGhost.app`, executable, Info.plist, `CFBundleIdentifier=com.testlab.tghost`, version/build, `MinimumOSVersion`, ARM64, frameworks, `Assets.car`, icons, `ThirdPartyLicenses.txt`, SHA-256. Unsigned Sideloadly signs with user's Apple ID. Reinstall over existing app only when preserving Bundle ID; do not delete app/database.

## Official Telegram migration on supported standard macOS runner

Worktree `C:\Users\User\TGhost-migration`. No paid runners.

Prerequisites independently verified: Xcode `26.6`, macOS `26`, Swift matching upstream, Bazel `8.4.2`, disk/RAM, cache, `sips`, Apple Silicon vs Intel checksum selection. `migration/telegram-ios/preflight.py` reads `versions.json` and checks actual Xcode first.

```bash
git submodule update --init --recursive --depth 1 --jobs 4   # only inside upstream/Telegram-iOS after preflight
python3 migration/telegram-ios/preflight.py
python3 migration/telegram-ios/build_candidate.py
```

Do not run heavy recursive checkout when preflight says toolchain blocked. Build uses upstream `build-system/Make/Make.py`, not XcodeGen. It writes private `upstream/Telegram-iOS/ghostgram-build.json`, chmod 0600, removes it in `finally`; patches generated external checkout, not source in this repo. It restores nothing else; use a disposable checkout or reverse patches for iterative tests, preserving local user changes. Never `git reset --hard`/`git clean`.

Configuration source `ios/TGhost/App/Secrets.swift` `apiId`, `apiHash`; existing API retained; no output. `bundle_id=com.testlab.tghost.upstream`; candidate separate; `team_id` placeholder used only because unsigned `--xcodeManagedCodesigning` flow needs a string, **not a real team or certificate**; disable provisioning profiles. No fake profile. No `appstore_id`, Siri/iCloud, premium purchase. Existing API ID/HASH must not appear in docs/logs/commits.

Output `migration/telegram-ios/artifacts/GHOSTGRAM-upstream-candidate.ipa`, `SHA256.txt`. Required output name before distribution `GHOSTGRAM-TelegramBase-12.9.3-ARM64.ipa` or actual upstream version. `build_candidate.py` output verification needs strengthening.

## Sideloadly

1. Download real IPA artifact ZIP and extract `.ipa`, don't extract `Payload`.
2. Sideloadly → IPA → own Apple ID → signing → install.
3. Legacy `com.testlab.tghost`, migration `com.testlab.tghost.upstream`, no claim transparent session transfer. Re-signing/paid Apple entitlements are separate.
4. Confirm actual app name `GHOSTGRAM`, actual icon, version/build; no Telegram branding leakage; `Info.plist`, frameworks, resources.
5. Physical iPhone smoke checklist in `DEVELOPMENT_HANDOFF.md`.
