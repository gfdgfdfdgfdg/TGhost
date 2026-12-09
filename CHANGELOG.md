# Changelog

## 0.2.1 build 5 development
- Render real video/animation/video-note, voice/audio, documents, WEBP stickers, animated TGS stickers via Lottie, WEBM stickers, formatted text, standard/custom emoji where renderable; download media; send documents.
- Add reactions, edit own text, forwarding, message pinning.
- Add own/other profiles, profile editing + avatar, contact creation/add, blocked users, privacy rules, per-chat notification controls, TDLib storage/data controls.
- Add appearance, language, Dynamic Type, reduce-motion settings; system dark/light.
- Add global message/chat/contact search; chat pinned/muted actions.
- Keep unverified playback/protected-content/server-permission/custom-emoji limitations explicit; no calls/multi-account/full cloud sync fake controls.
- Add shareable safe chat-list diagnostics; always query cached chats first; broader recovery.
- Bump build to 5; unsigned ARM64 IPA + protocol/package checks in CI; no real-account verification claimed.

## 0.2.1 build 4 development
- Fix main-list loading across repeated TDLib pages (safety bound: 50 pages; explicit error at cap), retain explicit chat-position removals; never erase newer order when an incoming snapshot omits chatListMain; getChats request limit is 500, not a claim that every account has been tested.
- Sort visible chats by signed int64 order/id descending; remove incorrect pinned/date overrides; retain archive/folder data untouched.
- Add explicit loading/ready/empty/error/offline states; render actionable retry states instead of labeling failures “no chats”; preserve loaded data and show errors.
- Reload chats on connection recovery and application resume; reject stale paginated list responses; add protocol regression tests for int64 and ordering.
- Persist per-chat drafts across navigation/restart; restore failed sends only when newer input was not typed; keep failed content; preserve permissions/delivery fields on message-content updates; make photo request IDs unique; improve chat close/send targeting and history terminal checks.
- No multi-account, cloud draft sync, archive/folder UI, physical-device or authenticated live-account verification added.

## 0.2.0 development
- Reconcile unfinished SwiftUI redesign with AppModel; native Chats/Contacts/Ghost/Settings navigation.
- Integrate contacts and active-session management through TDLib.
- Connect photos, replies, delete confirmation, copy restrictions and history pagination to chat UI.
- Correct int64 decoding, avatars, usernames, reply/photo payloads and download result routing.
- Guard stale search/history responses and show failed/pending/read message states.
- Preserve composer text until the send request is accepted.
- Apply violet base colors and accurate independent-client labeling.
- Disable old deleted-message retention and status suppression.
- Add protocol model tests and development continuity documents.

This is not feature-complete; see FEATURE_MATRIX.md and KNOWN_ISSUES.md.
