# GHOSTGRAM master plan
Updated 2026-12-08. Continue the existing TGhost repository; do not recreate it.

| Phase | Deliverable | Status |
|---|---|---|
| 0 | Source, protocol, build and dependency audit | Initial audit complete; full security/license review remains |
| 1 | Stable transport, account isolation, persistence and request lifecycle | In progress |
| 2 | Standard Telegram messaging, media, profiles, groups, search and settings | Partial |
| 3 | Complete violet native design and original assets | Token foundation only |
| 4 | Accessible motion and interaction system | Partial legacy components |
| 5 | Exclusive tools with real logic | Not implemented |
| 6 | Privacy center and opt-in encrypted own-data archives | Not implemented |
| 7 | Performance profiling and optimization | Not measured |
| 8 | Protocol, simulator and device regression tests | Protocol tests added; device tests pending |
| 9 | Verified unsigned ARM64 IPA and screenshots | Build pending |

Gate each phase on a successful build or an explicit blocker. Preserve bundle ID com.testlab.tghost, tgdb/tgfiles paths, sessions and signing configuration. Use the existing pinned TDLib package. Never label UI-only controls as implemented features. Next work is in NEXT_STEPS.md.
