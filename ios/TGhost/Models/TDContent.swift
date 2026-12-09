import Foundation

/// Input content for the pinned TDLib schema (96f502d3).
enum TDContent {
    static func text(_ text: String) -> [String: Any] {
        ["@type": "inputMessageText",
         "text": ["@type": "formattedText", "text": text],
         "clear_draft": true]
    }

    static func photo(path: String, width: Int, height: Int, caption: String) -> [String: Any] {
        ["@type": "inputMessagePhoto",
         "photo": ["@type": "inputPhoto",
                   "photo": ["@type": "inputFileLocal", "path": path],
                   "width": width, "height": height],
         "caption": ["@type": "formattedText", "text": caption]]
    }

    static func document(path: String, fileName: String, mimeType: String, caption: String) -> [String: Any] {
        ["@type": "inputMessageDocument",
         "document": ["@type": "inputDocument",
                      "document": ["@type": "inputFileLocal", "path": path],
                      "thumbnail": NSNull(),
                      "disable_content_type_detection": false],
         "caption": ["@type": "formattedText", "text": caption]]
    }

    static func sticker(path: String, emoji: String, width: Int, height: Int) -> [String: Any] {
        ["@type": "inputMessageSticker",
         "sticker": ["@type": "inputSticker",
                     "sticker": ["@type": "inputFileLocal", "path": path],
                     "thumbnail": NSNull(),
                     "width": width, "height": height],
         "emoji": emoji]
    }

    static func reply(to messageId: Int64) -> [String: Any] {
        ["@type": "inputMessageReplyToMessage", "message_id": messageId]
    }
}
