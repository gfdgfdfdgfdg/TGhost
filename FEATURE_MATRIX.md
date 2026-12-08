# Feature matrix

Implemented-in-source does not mean tested on device. No live-account verification was performed for this patch.

| Capability | State | Evidence / limitation |
|---|---|---|
| Phone/code/2FA auth | Existing source; user reports prior device success | Preserved TDLib auth path |
| Multiple accounts | Absent in inspected source | Single AppModel/engine/database |
| Main chat list | Partial, repaired | loadChats/getChats, server order, unread updates |
| Chat search | Source integrated | Debounce and generation guard; no global message search |
| Message history | Partial, repaired | Pagination/request identity/error recovery; memory bounding pending |
| Text send/receive | Source integrated | Pending/failure/read state; composer clears after TDLib acceptance |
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
| Build | Baseline verified; patch pending | See PROJECT_STATE.md |
