# Feature matrix

Implemented-in-source does not mean tested on device. No live-account verification was performed for this patch.

| Capability | State | Evidence / limitation |
|---|---|---|
| Phone/code/2FA auth | Existing source; user reports prior device success | Preserved TDLib auth path |
| Multiple accounts | Absent in inspected source | Single AppModel/engine/database |
| Main chat list | Partial, source-fixed; real-account verification pending | Repeated loadChats pages, getChats reconciliation, chatListMain int64 order/id sorting, no-clobber positions, stale response rejection, explicit removal; order=0, loading/ready/empty/error/offline states; reload on connectionReady/resume; no archive/folder scope yet |
| Chat search | Source integrated | Debounce and generation guard; no global message search |
| Message history | Partial, repaired | Pagination/request identity/error recovery; older-page dedup; correct terminal check; content updates preserve permissions/delivery fields; memory bounding pending; real-account verification pending |
| Text send/receive | Partial, source-integrated; real-account verification pending | Pending/failure/read state; per-chat persisted local drafts; failed-send restoration without overwriting newer input; unique request IDs; composer clears after TDLib acceptance; not cloud draft sync |
| Reply/copy/delete | Source integrated | API reply type corrected; can_be_saved gates copying; permission UI incomplete |
| Photos | Source integrated | PhotosPicker, inputPhoto payload, download and viewer; live test pending |
| Video/audio/documents/stickers | Metadata only | No functional viewers/uploaders |
| Contacts | Source added | getContacts/getUser/createPrivateChat |
| Active sessions | Source added | List and revoke other sessions |
| Profile | Partial | Own name/username/avatar, no full user profile |
| Groups/channels | Partial | History only, no administration |
| Archive/pinned/folders | Partial metadata | No complete management UI |
| Stories/calls/push | Absent | No fake controls |
| Notifications/privacy settings | Absent | Local media auto-download preference works in source |
| Theme | Partial | Violet tokens/native tabs, no complete redesign |
| Ghost Archive/Profile History | Absent | Legacy deleted retention disabled; explicit clear available |
| Face ID/PIN/secure folders | Absent | No placeholder toggles |
| Build | Unsigned ARM64 IPA + package checks passed; simulator separate; physical-device/live-account checks pending | GHOSTGRAM 0.2.1 build 4; see PROJECT_STATE.md |
