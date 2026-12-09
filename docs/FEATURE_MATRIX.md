# Feature matrix

Status values: `VERIFIED`, `IMPLEMENTED`, `PARTIAL`, `BLOCKED`, `MISSING`. CI compilation alone does not make `VERIFIED`. No live iPhone testing in current session.

## Legacy native GHOSTGRAM build 6 (`ghostgram/native-baseline`)

| Area | Status | Evidence / limitation |
|---|---|---|
| Unsigned ARM64 IPA build 6 | `VERIFIED` (CI, not physical) | Run 48297668852, artifact 16282725436; protocol, iPhoneOS, package, ARM64, bundle; not real account/iPhone |
| Real chat list bug | `IMPLEMENTED`, live retest pending | `chatPosition.list`; raw JSON regressions; incorrect `chat_list` corrected; not real account verified |
| Real chat list completeness | `PARTIAL` | cached/remote pages, order=0, stale checks, errors; archive/folders incomplete; root cause on user's iPhone still requires diagnostic |
| Existing session persistence | `IMPLEMENTED`, untested | Paths/database encryption/session config unchanged; update test pending |
| Send/receive text + failure | `PARTIAL` | Source implemented + model tests; live test pending; drafts local not cloud |
| Message history | `PARTIAL` | Pagination/dedup/recovery; no hard memory bound |
| Photo render/send/download | `PARTIAL` | Source; live test pending |
| Video/animation/video-note | `PARTIAL` | Inline playback after download; no send; platform playback; no GIF guarantee |
| Voice/audio | `PARTIAL` | Render + AVPlayer; no send/record; OGG Opus platform support |
| Documents | `PARTIAL` | Real download/send/share; no type-specific viewer |
| Stickers + emoji | `PARTIAL` | WEBP; TGS Lottie; WEBM attempt; formatted + renderable custom emoji; no picker/send; animated custom emoji incomplete |
| Reactions | `PARTIAL` | Emoji add/remove + render; custom/paid incomplete; precise permissions incomplete |
| Edit/forward/pin | `PARTIAL` | Text edit; one-message forward; message/chat pinned where server permits; server checks; incomplete permission UI |
| Profiles + contacts | `PARTIAL` | View/edit; avatar; contacts add; block; no full history/admin; physical check pending |
| Groups/channels | `PARTIAL` | History + some operations; no full administration; live check pending |
| Privacy/data/notifications | `PARTIAL` | Real TDLib rules + blocked + per-chat mute + storage; not complete |
| Multi-account | `MISSING` | One engine/db; no migration |
| Calls | `MISSING` in native | Need official VoIP/CallKit + entitlements + APNs; no fake controls |
| Stories | `MISSING` | None |
| Archive/folders | `PARTIAL` | Positions retained; no complete scope/management |
| Ghost features | `MISSING` / `PARTIAL` legacy | Ghost legacy flags ineffective; no encrypted own-data archive; no secret-chat extension; no protected bypass |
| Design | `PARTIAL` | Violet tokens + layout hotfixes; no verified full responsive redesign; no full original assets |

## Official Telegram-iOS migration

| Area | Status | Evidence / limitation |
|---|---|---|
| Pinned source checkout | `PARTIAL` | Official 12.9.3 commit; recursive checkout preflight; source components |
| Compatible Xcode/Bazel | `PARTIAL` | Standard runner Xcode 26.6; Bazel 8.4.2 Intel checksum; no paid runner |
| Unsigned ARM64 IPA | `PARTIAL` / build in progress | Run 483026; no verified new IPA yet; current output separate candidate |
| Branding/API/icon | `PARTIAL` | GHOSTGRAM display + icon replacement script; API reads existing private; separate bundle; license inventory |
| Core Telegram features | `MISSING` verification | Official components present in source only; no real functional audit until IPA |
| Session transfer | `MISSING` | TDLib ≠ Postbox; clean login or verified migration; no session reset |
| Full product parity | `PARTIAL` by upstream source / `IMPLEMENTED` only after tests | No claims from pinned source alone |
| Signing-dependent calls/push | `BLOCKED` for distribution | Calls source in upstream; needs valid signing/entitlements/APNs/CallKit; unsigned sideload can't prove |
| Liquid Glass/full redesign | `MISSING` | Phase III gate not started on official migration |
