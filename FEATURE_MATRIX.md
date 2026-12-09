# Feature matrix

Implemented-in-source does not mean tested on device. No live-account verification was performed for this patch.

| Capability | State | Evidence / limitation |
|---|---|---|
| Phone/code/2FA auth | Existing source; user reports prior device success | Preserved TDLib auth path |
| Multiple accounts | Absent in inspected source | Single AppModel/engine/database |
| Main chat list | Partial, source-fixed; real-account verification pending | Repeated loadChats pages, getChats reconciliation, chatListMain int64 order/id sorting, no-clobber positions, stale response rejection, explicit removal; order=0, loading/ready/empty/error/offline states; reload on connectionReady/resume; no archive/folder scope yet |
| Chat search | Source integrated | Debounce and generation guard; local chat matches + server chat search; no per-chat filtered history in list |
| Global search | Partial | Global `searchMessages`, chats, locally loaded contacts, message results; no server `searchContacts`, public-chat search, media filters, pagination; live test pending |
| Message history | Partial, repaired | Pagination/request identity/error recovery; older-page dedup; correct terminal check; content updates preserve permissions/delivery fields; memory bounding pending; real-account verification pending |
| Text send/receive | Partial, source-integrated; real-account verification pending | Pending/failure/read state; per-chat persisted local drafts; failed-send restoration without overwriting newer input; unique request IDs; composer clears after TDLib acceptance; not cloud draft sync |
| Reply/copy/delete | Source integrated | API reply type corrected; can_be_saved gates copying; permission UI incomplete |
| Photos | Source integrated | PhotosPicker, inputPhoto payload, download and viewer; live test pending |
| Video / animation / video notes | Partial | Inline AVKit playback after real download; format support is platform-dependent; no upload; live test pending |
| Voice / audio | Partial | Render waveform placeholder + AVPlayer after download; voice-note sending not added; OGG Opus playback depends on system support; no recording; live test pending |
| Documents | Partial | Real download + ShareLink + document send; no in-app type-specific viewer; live test pending |
| Stickers | Partial | WEBP rendering; TGS animated rendering via Lottie; WEBM attempted via AVKit; thumbnail/emoji fallback; no sticker-picker/send; custom emoji static inline + original emoji fallback; animated custom emoji not inline; live test pending |
| Emoji | Partial | Standard Unicode emoji; TDLib formatted entities; custom emoji resolution for renderable static images; animated custom emoji fallback; no emoji keyboard/picker; live test pending |
| Reactions | Partial | Render chosen/count reactions; add/remove emoji; quick reactions; server permissions enforced but precise availability not fully queried; custom/paid reactions not rendered actionably; live test pending |
| Editing / forwarding / pinned | Partial | Edit own text; forward one message; pin/unpin; server permissions; no media editing; live test pending |
| Contacts | Partial | getContacts/getUser/createPrivateChat; importContacts; add existing contact; phone contact creation; contact removal not added; live test pending |
| Active sessions | Source added | List and revoke other sessions; not live tested |
| Profile | Partial | View other users; own name/last/first/username/bio/avatar; public/private profile privacy server-side; no full profile/history/photo management; live test pending |
| Groups/channels | Partial | History only, no administration |
| Archive/pinned/folders | Partial | Chat pinned/unpinned; chat list pinned order; no archive scope, folder scope/management, complete list sources; message pinned separate |
| Stories/calls/push | Absent | No fake controls; calls require real TDLib call + VoIP media transport/CallKit + entitlements |
| Notifications | Partial | Per-chat mute/unmute; no push entitlements, sound/preview/detail rules, scope/global settings, scheduled delivery |
| Privacy | Partial | Real TDLib user privacy rules for listed settings; simple allow-all/contacts/none replaces custom rules; blocked users; no secret-chat extension of privacy |
| Data/storage | Partial | Real TDLib storage stats; optimize; clear local TDLib + app drafts; no full auto-download per type/cache limits/export; local history memory bounding pending |
| Account | Partial | Own profile; active sessions; logout; no account creation/deletion/password/2FA management after login; no multi-account |
| Theme/language/accessibility | Partial | System/dark/light; Russian/English locale; persisted Dynamic Type size; reduce-motion; no complete Dynamic Type/font scaling redesign |
| Theme | Partial | Violet tokens/native tabs; no complete redesign; user requested reference artwork not fully integrated |
| Ghost Archive/Profile History | Absent | Legacy deleted retention disabled; explicit clear available |
| Face ID/PIN/secure folders | Absent | No placeholder toggles |
| Build | Unsigned ARM64 IPA + package checks passed; simulator separate; physical-device/live-account checks pending | GHOSTGRAM 0.2.1 build 5 in progress; see PROJECT_STATE.md |
