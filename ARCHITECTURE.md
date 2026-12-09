# Architecture

SwiftUI iOS 17+, XcodeGen, Swift 5 mode, TDLib JSON C API. AppModel is @MainActor and owns TDEngine, auth stage, chat/user/message caches and published UI state. TDEngine uses background send/receive queues. JSON helpers are isolated in Models/TDJSON.swift for Foundation-only tests.

Current persistence: TDLib Application Support/tgdb and tgfiles; legacy UserDefaults preferences; old plaintext tghost-deleted.json. The legacy archive is no longer read on startup or populated by deletion updates; explicit user clearing remains available. Existing session paths and database encryption parameters are unchanged to avoid invalidating sessions. Keychain migration and archive encryption are outstanding.

Navigation: native TabView with Chats, Contacts, Ghost, Settings. ChatList owns search/navigation. Contacts calls getContacts/getUser/createPrivateChat. Sessions calls getActiveSessions/terminateSession with a destructive confirmation. Ghost accurately describes archive work as unavailable.

Protocol audit uses tdlib/td commit 96f502d3, matching TDLibFramework 1.8.71-96f502d3. TDLib int64 values may arrive as decimal strings; IDs/orders must not be decoded via floating point. Avatar small fields are file objects, whereas message photo sizes wrap file under photo. inputMessagePhoto requires inputPhoto; reply type is inputMessageReplyToMessage.

Next architecture work: shared receive dispatcher routing @client_id, isolated AccountContext per database, cancellable request registry with deadlines, repository protocols and mock transport, bounded per-chat history windows, async downsampled image cache, account-scoped secure persistence. Do not start a receive loop per account: td_receive is process-global. Do not mix Telegram-iOS internal stack with TDLib UI without a separate migration decision.

Transport update (2026-12-09): TDEngine registers unique request tokens with 45-second monotonic deadlines, serializes callbacks, ignores late/duplicate replies, stops on authorizationStateClosed and explicitly sends getOption(version) to activate TDLib. AppModel enqueues events directly on the main queue to preserve reception order. A shared multi-account receiver is still pending.
