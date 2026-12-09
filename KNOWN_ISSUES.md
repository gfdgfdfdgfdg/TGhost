# Known issues

- Unsigned iPhone build, protocol tests, package checks and ARM64 inspection passed in CI; no physical iPhone or authenticated live-account test has been performed. Simulator status is tracked separately and is not physical-device verification.
- Not a full Telegram client: several media formats, complete reactions/editing/forwarding permission checks, archive/folders, stories, complete profiles/administration, calls, cloud sync, notifications and privacy details remain incomplete. Source-implemented features are not live-account verified.
- Multiple-account architecture is absent in this checkout despite the initial brief. Preserve existing database before any migration.
- TDEngine lifecycle/receive thread needs a shared multi-client dispatcher and synchronization audit.
- Message permissions should use getMessageProperties, not outgoing-only assumptions. Server currently enforces deletion permissions; UI needs precise availability.
- Requests time out after 45 seconds. A timeout does not prove a mutation failed; automatic resend is intentionally disabled. Some empty/error UI states still need refinement.
- History no longer discards freshly paginated older messages, but needs a bounded bidirectional window; current in-memory growth is unbounded.
- File owner registry handles one message per file; shared media files and avatar replacement need stronger cache ownership.
- Photo conversion/cache loading still occurs on main actor and can cause large-image memory spikes.
- Per-chat local drafts are persisted in UserDefaults, but Telegram cloud-draft synchronization is not implemented; message sending while switching tabs requires device regression testing.
- TDLib database encryption key remains empty to preserve session compatibility; Keychain-backed migration is not implemented.
- Legacy plaintext archive file is retained but no longer populated or loaded at startup; explicit user deletion is available.
- Existing tracked API configuration retained per user's explicit instruction; no new credential values may appear in reports.
- TDLib, TDLibFramework, Lucide and Lottie notices are bundled. Transitive binary dependencies (OpenSSL/zlib etc.) still need a full distribution review.
- Optional simulator authorization smoke did not produce a screenshot. On run 48202215182 iPhone 17 Pro failed data migration/boot (Status=4294967295; terminal Finished); xcodebuild then reported no matching destination. The overall run can still be `success` because this step is `continue-on-error`; it is not counted as simulator verification. No screenshots, accessibility audit, 60/120Hz measurements, or physical-device tests yet.


## 2026-12-09 — Empty chat-list root cause, 0.2.2 build 6
Confirmed against pinned tdlib/td@96f502d3 td_api.tl: chatPosition has `list`, while loadChats/getChats requests have `chat_list`. Both snapshot and update parsing incorrectly read chat_list, leaving every order zero and hiding fetched chats. Existing tests duplicated that incorrect field. Corrected shared parser and routed updateChatPosition through it; request payloads unchanged. Added raw JSON regression coverage for visible snapshot, live position, archive exclusion and removal. Preserves prior build 5 features, database, sessions and bundle ID. CI validation pending; real account/device verification remains required.

