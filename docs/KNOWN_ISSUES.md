# Known issues

## Official migration blockers

- Current build `48302674782` in progress at last check; need actual terminal output. Previous `WidgetExtension` provisioning error was addressed by empty missing-profile return; verify no later Apple rule requires profile. `WidgetExtension`, ShareExtension, NotificationService, Broadcast extensions, app extensions, Watch apps, and main app each need provisioning/signing review for final signed release; unsigned candidate must not claim those work.
- `provisioning_profile.bzl` patch returns no bundle files only when profile missing; it doesn't create or fake profile. Final sideloaded IPA can be re-signed, but app groups/keychain/notification/CallKit entitlements need correct Apple ID/team registration; placeholder `GHOSTGRAM0` not a real team.
- `disable_legacy_signing` + `disableProvisioningProfiles`, `apple.codesign` feature choices require testing; no signed artifacts claimed. `--xcodeManagedCodesigning` may still inspect Xcode accounts; CI uses `xcodeManagedCodesigning`, actual runner no profiles. Failure logs can contain paths but must not contain secrets.
- API ID/HASH private read; no generated `ghostgram-build.json` left; output redaction for printed lines. Source already has existing repo credential history note from legacy; no new secret printing. Verify artifact doesn't embed secrets in logs; normal app API credentials may be embedded in binary as Telegram requires.
- Packaging checks insufficient: verify `Payload/Telegram.app` vs renamed `TGhost`/`GHOSTGRAM.app`, actual display name vs app folder; ARM64; `Info.plist`; version/build; `MinimumOSVersion`; required frameworks; extensions; resource bundles; `InfoPlist.strings`; icons; `Assets.car`; entitlements; `PkgInfo`; no Telegram branding; no protected content bypass. `CFBundleDisplayName` check + id check only currently.
- Branding script replaces `<string>Telegram</string>`, perhaps only one occurrence; icons rescaled but app icon original GHOSTGRAM already; output name `GHOSTGRAM-upstream-candidate`, not required `GHOSTGRAM-TelegramBase-12.9.3-ARM64`. Full legal notice/source-offer inventory.
- `source_components` preflight only checks directories; recursive checkout, `.xcodeproj` generation, Swift syntax, native build separate. `report.json` sanitized fields but logs must not print secrets.
- Xcode pinned 26.6; macOS 26; Bazel 8.4.2; upstream pinned revision 12.9.3 older than latest; API/ABI + security review. No Xcode 27.1 available; no paid runner.
- `cacheDir`, `disk_cache`, source checkout + build outputs can consume disk; jobs=3; 90-minute timeout. No final performance profiling.
- No physical iPhone; no Sideloadly installation verification; no real account; no simulator result substituted. No multi-account data isolation or session transfer.

## Native legacy known issues

- Build 6 chat list source fix verified against raw protocol test + CI, but actual existing Telegram account on iPhone pending. If still empty, inspect `chatListDiagnosticReport`, `@extra`, connection/auth, `order`, `@type chatListMain`, `order=0`, `updateChatPosition`, `loadChats`, `getChats`, `getChat`, stale generation; no conversation contents.
- Chat list `getChats` cap 500, `loadChats` cap 50; remote reconciliation incomplete; archive/folders not complete.
- History memory unbounded; media file ownership/cache incomplete; downloads format-dependent; no voice/video/sticker sending; full cloud drafts absent.
- Failed/sent/read precise `messageProperties`, editing/forwarding/reactions/pin permissions incomplete. Delete server authoritative. No protected-content bypass.
- No calls audio/video; stories; full groups/channels admin; multi-account; secure Keychain migration; secret chats; self-destruct handling; protected content; offline rich sync; push; share; links; full design/Dynamic Type/accessibility.
- Optional simulator `iPhone 17 Pro` data migration/boot failed (`Status=4294967295`, terminal Finished) on earlier runs; `continue-on-error` can make overall run `success`, not simulator proof. Other runs cancelled after required checks; not failures of app.
