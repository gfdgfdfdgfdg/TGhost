# Project state
Updated 2026-12-08. This is a development checkpoint, not a production release.

Baseline main: ffaf87d981d8c87e9d8d1bedabf1f99b0116fd35.
Last verified baseline Actions run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/47933248216 (success, v0.1.0).
Local baseline dist/TGhost-unsigned.ipa: version 0.1.0 build 1, bundle com.testlab.tghost; not a new build.

At session start five tracked Swift files were modified, plus untracked GhostSettings, icon renderer/catalog, MainTabsView and SVG resources. They were a partially integrated redesign. Preserve that work. ChatView and SettingsView referenced removed AppModel members; MainTabsView referenced missing screens. The current patch reconciles those interfaces.

Current patch adds real TDLib contacts/session screens, connects photo/reply/delete/history UI, corrects JSON decoding and schema payloads, and introduces protocol model tests. All features need device verification. No simulator or physical iPhone has been exercised in this session. No new IPA is claimed until CI succeeds.

The local environment temporarily became unavailable and then recovered. All local edits survived. GitHub connector can access the repository; shell network access fails through its configured proxy. Use connector Git tree/commit/ref operations if direct push remains unavailable. User authorized using existing API configuration without requiring manual GitHub Secrets setup; do not print credential values.

Multiple-account support claimed in the initial brief is not present in the inspected source: one engine and one fixed database path exist. Treat it as unverified/absent here, not as a working feature to delete.



## Build checkpoint — 2026-12-09
Commit ba7f46d1462e9779a72f8885bb885b5a48cb5101 on ghostgram/native-baseline compiled for iPhone, passed protocol model tests, packaged and verified unsigned IPA 0.2.0 build 2. Run: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587 . Artifact: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48197229587/artifacts/16233803219 (13,171,926 bytes ZIP). ZIP SHA256: 2d6b227b048c203b7f57fabfccbf2910f2b33dec26a2e98f97196a7c8fabf714 . Optional simulator screenshot step was still running when artifact was retrieved; no physical-device testing claimed. Local dist/TGhost-unsigned.ipa remains OLD baseline: shell download failed through configured proxy. Download the NEW artifact from GitHub. Fixed Swift optional exclusivity and SVG CGFloat ambiguity; added initial TDLib request, ordered callbacks, unique request correlation and timeouts. Main unchanged. Local git status remains dirty because commits were created remotely through the connector. Full master specification remains incomplete.

## Build checkpoint - 2026-12-09 (continuation)
Code commit 29a625dab22c5fe56e404fd355215c6dbd344e47 on ghostgram/native-baseline; GHOSTGRAM 0.2.1 build 4; Bundle Identifier com.testlab.tghost; existing tgdb/tgfiles paths, session settings, authorization configuration and pinned TDLib version unchanged. Local original uncommitted work was preserved and reconciled; no reset/clean; no repository replacement; local backups and original-change stash retained; local dist OLD IPA not replaced.

Successful unsigned iPhone CI run https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48202215182 at code commit 29a625dab22c5fe56e404fd355215c6dbd344e47: protocol regressions; XcodeGen; package resolution; Release iPhoneOS ARM64; IPA packaging; Info.plist; version/build; Bundle Identifier; frameworks/resources; SHA-256. New artifact TGhost-unsigned-ipa: https://github.com/gfdgfdfdgfdg/TGhost/actions/runs/48202215182/artifacts/16237381431 . Artifact ZIP size 13,196,062 bytes; contained unsigned IPA size 13,220,224 bytes; IPA SHA-256 fa412f34a72318f1d911c55e6b1f8f6ba8f01aa33ef02c61d85620f29e47a434 . Downloaded artifact independently checked Payload/TGhost.app, executable, Info.plist, Assets.car, AppIcon, ThirdPartyLicenses, TDLibFramework.framework; Mach-O CPU type ARM64; iOS minimum 17.0; version 0.2.1 (4); display name GHOSTGRAM; Bundle Identifier com.testlab.tghost. No API ID/HASH or session contents printed.

Not verified: existing authorized session + previously existing chats/history on physical iPhone; live incoming/outgoing text/media; failure recovery with real account; cloud drafts; pagination against large account; multi-account; complete master scope. No physical iPhone testing claimed. Simulator result, if any, is not physical-device verification. On run 48202215182 overall `continue-on-error`, optional iPhone 17 Pro simulator authorization smoke FAILED to boot/migrate (Status=4294967295, terminal Finished); no destination was available to xcodebuild and no screenshot artifact was uploaded. The run's overall conclusion `success` reflects `continue-on-error`, not simulator success. Required unsigned IPA checks passed.
