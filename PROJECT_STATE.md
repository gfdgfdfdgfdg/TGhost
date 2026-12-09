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
