import Foundation

struct ChatSummary: Identifiable, Equatable, Hashable {
    let id: Int64
    var title: String
    var unreadCount: Int
    var lastText: String
    var lastDate: Date?
    var order: Int64

    var subtitle: String {
        if lastText.isEmpty { return "No messages yet" }
        return lastText
    }
}

struct MessageItem: Identifiable, Equatable {
    let id: Int64
    let chatId: Int64
    var text: String
    var isOutgoing: Bool
    var date: Date
    var kind: Kind

    enum Kind: String {
        case text, photo, video, voice, sticker, document, other
    }

    static func from(_ json: [String: Any]) -> MessageItem? {
        let id = json.int64("id")
        guard id != 0 else { return nil }

        let content = json.dict("content") ?? [:]
        let contentType = content.string("@type")
        let text = messageText(content: content, type: contentType)

        let kind: Kind
        switch contentType {
        case "messageText": kind = .text
        case "messagePhoto": kind = .photo
        case "messageVideo": kind = .video
        case "messageVoiceNote": kind = .voice
        case "messageSticker": kind = .sticker
        case "messageDocument": kind = .document
        default: kind = .other
        }

        return MessageItem(
            id: id,
            chatId: json.int64("chat_id"),
            text: text,
            isOutgoing: json.bool("is_outgoing"),
            date: Date(timeIntervalSince1970: TimeInterval(json.int64("date"))),
            kind: kind
        )
    }

    private static func messageText(content: [String: Any], type: String) -> String {
        switch type {
        case "messageText":
            return (content.dict("text") ?? [:]).string("text")
        case "messagePhoto":
            return (content.dict("caption") ?? [:]).string("text")
        case "messageVideo":
            return (content.dict("caption") ?? [:]).string("text")
        case "messageVoiceNote":
            return (content.dict("caption") ?? [:]).string("text")
        case "messageSticker":
            return (content.dict("sticker") ?? [:]).string("emoji")
        case "messageDocument":
            let name = (content.dict("document") ?? [:]).string("file_name")
            return name.isEmpty ? "Document" : name
        default:
            return ""
        }
    }
}
