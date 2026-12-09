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
