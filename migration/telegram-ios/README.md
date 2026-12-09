# GHOSTGRAM official-client migration

Pinned official source: https://github.com/TelegramMessenger/Telegram-iOS/tree/4334a025cfdfcbf10ed5d98d5f07914797e7c19f

This is source integration, NOT a completed client or an IPA. Existing TDLib app and its workflow remain intact on ghostgram/native-baseline. The independent migration/telegram-ios branch references the full official client as a pinned submodule. Run git submodule update --init --recursive only after resolving toolchain requirements; preflight first fetches the parent checkout without the expensive recursive dependencies.

## Decision
Reuse the complete official Telegram application architecture (TelegramCore, TelegramUI, Postbox, calling stack), rather than extracting interdependent screens into SwiftUI/TDLib. Swiftgram and Nicegram reuse the same base and build system and do not remove the toolchain dependency. Their inspected heads also require Xcode 27.1. Official inspected pin requires Xcode 27.1/macOS 27/Bazel 9.2.0. No automatic version-check bypass or paid runner.

## Preservation and release gates
- Keep current com.testlab.tghost, tgdb/tgfiles and sessions untouched. Candidate identity is com.testlab.tghost.upstream until migration is verified; do not install it over the legacy app as a claimed transparent upgrade.
- TDLib databases cannot simply be opened as Postbox databases. Session transfer is NOT implemented; a new login may be necessary. Local drafts/archives need explicit export/import. No deletion/reset.
- Keep existing API configuration private in build steps. Do not copy upstream example API credentials or request user setup again. No configuration is yet generated.
- GHOSTGRAM branding must be applied before distributing a candidate; do not ship the Telegram name/icon.
- Preserve all upstream/third-party notices and publish corresponding modified source. Exact license inventory is a release gate; do not invent a single license for every dependency.
- Calls exist in upstream source, but background incoming calls and push need valid signing, entitlements and registration; unsigned sideloaded IPA does not prove these work.
- No new feature is marked implemented in the legacy app merely because upstream code is pinned.

## Next
Read report.json artifact. Resolve toolchain mismatch using a compatible upstream revision or a suitable standard runner, with evidence, before heavy recursive checkout. Then adapt upstream Bazel unsigned build, configuration and branding, compile a separate candidate, and verify live-account scenarios. Do not rerun the legacy IPA workflow to claim that it contains the official client.

## Compatible first candidate
Latest-head preflight run 48300655222 downloaded official source successfully but proved Xcode 27.1 unavailable; standard runner has 26.6. Selected official 12.9.3 commit 20af340d9cd99445d83dc6928cff41c708ef6da7 (2026-07-25), requiring Xcode 26.6, as the first migration candidate. Native dependencies and a full unsigned Bazel build now follow toolchain preflight. No paid runners. Candidate bundle is separate; existing API configuration read privately, source notices retained, icon/name replaced. This older base is NOT claimed to contain latest 13.5 features; update/security review required before daily-use release.
