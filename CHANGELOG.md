# Changelog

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
