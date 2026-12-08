import Foundation

// MARK: - Чат

enum ChatKind: String, Codable {
    case `private`, group, channel, secret, saved, other

    var icon: String {
        switch self {
        case .private: return "person"
        case .group: return "people"
        case .channel: return "megaphone"
        case .secret: return "lock"
        case .saved: return "bookmark"
        case .other: return "chat"
        }
    }

    var label: String {
        switch self {
        case .private: return "Личный чат"
        case .group: return "Группа"
        case .channel: return "Канал"
        case .secret: return "Секретный чат"
        case .saved: return "Избранное"
        case .other: return "Чат"
        }
    }
}

struct ChatSummary: Identifiable, Hashable {
    let id: Int64
    var title: String
    var kind: ChatKind
    var unreadCount: Int
    var lastText: String
    var lastDate: Date?
    var order: Int64
    var photoFileId: Int?
    var photoPath: String?
    var isMuted: Bool
    var isPinned: Bool
    var lastSenderName: String?

    var subtitle: String {
        if lastText.isEmpty { return "Нет сообщений" }
        if let sender = lastSenderName, !sender.isEmpty, kind == .group || kind == .channel {
            return "\(sender): \(lastText)"
        }
        return lastText
    }

    var hasUnread: Bool { unreadCount > 0 }
}

// MARK: - Сообщение

struct MessageItem: Identifiable, Hashable {
    enum Kind: String, Codable {
        case text, photo, video, voice, sticker, document, animation, poll, location, call, other
    }

    let id: Int64
    let chatId: Int64
    var text: String
    var isOutgoing: Bool
    var date: Date
    var kind: Kind
    var senderName: String?
    var senderId: Int64?
    var replyToId: Int64?
    var replyPreview: String?
    var replySender: String?
    var isDeleted: Bool = false
    var deletedDate: Date?
    var photoFileId: Int?
    var photoPath: String?
    var photoWidth: Int = 0
    var photoHeight: Int = 0
    var isEdited: Bool = false
    var isUnread: Bool = false
    var isPending: Bool = false
    var sendFailed: Bool = false
    var canSave: Bool = false

    static func from(_ json: [String: Any], chatId overrideChatId: Int64? = nil) -> MessageItem? {
        let id = json.int64("id")
        guard id != 0 else { return nil }

        let content = json.dict("content") ?? [:]
        let contentType = content.string("@type")

        let sender = json.dict("sender_id") ?? [:]
        var senderId: Int64?
        switch sender.string("@type") {
        case "messageSenderUser": senderId = sender.int64("user_id")
        case "messageSenderChat": senderId = sender.int64("chat_id")
        default: senderId = nil
        }

        let reply = json.dict("reply_to") ?? [:]
        let replyId = reply.string("@type") == "messageReplyToMessage" ? reply.int64("message_id") : nil

        let photo = photoInfo(from: content)

        var item = MessageItem(
            id: id,
            chatId: overrideChatId ?? json.int64("chat_id"),
            text: text(from: content, type: contentType),
            isOutgoing: json.bool("is_outgoing"),
            date: Date(timeIntervalSince1970: TimeInterval(json.int64("date"))),
            kind: kind(from: contentType),
            senderName: nil,
            senderId: senderId,
            replyToId: replyId,
            replyPreview: nil,
            replySender: nil,
            photoFileId: photo?.fileId,
            photoWidth: photo?.width ?? 0,
            photoHeight: photo?.height ?? 0,
            isEdited: json.int64("edit_date") > 0
        )
        // Read state comes from chat.last_read_outbox_message_id, not is_read.
        item.canSave = json.bool("can_be_saved")
        item.isUnread = item.isOutgoing
        let sending = json.dict("sending_state")?.string("@type")
        item.isPending = sending == "messageSendingStatePending"
        item.sendFailed = sending == "messageSendingStateFailed"
        return item
    }

    private static func kind(from type: String) -> Kind {
        switch type {
        case "messageText": return .text
        case "messagePhoto": return .photo
        case "messageVideo": return .video
        case "messageVoiceNote": return .voice
        case "messageSticker": return .sticker
        case "messageDocument": return .document
        case "messageAnimation": return .animation
        case "messagePoll": return .poll
        case "messageLocation", "messageVenue": return .location
        case "messageCall": return .call
        default: return .other
        }
    }

    private static func text(from content: [String: Any], type: String) -> String {
        switch type {
        case "messageText":
            return (content.dict("text") ?? [:]).string("text")
        case "messagePhoto", "messageVideo", "messageVoiceNote", "messageAnimation", "messageDocument":
            let caption = (content.dict("caption") ?? [:]).string("text")
            if !caption.isEmpty { return caption }
            switch type {
            case "messagePhoto": return ""
            case "messageVideo": return "Видео"
            case "messageVoiceNote": return "Голосовое сообщение"
            case "messageAnimation": return "GIF"
            default:
                let name = (content.dict("document") ?? [:]).string("file_name")
                return name.isEmpty ? "Документ" : name
            }
        case "messageSticker":
            let emoji = (content.dict("sticker") ?? [:]).string("emoji")
            return emoji.isEmpty ? "Стикер" : "\(emoji) Стикер"
        case "messagePoll":
            return (content.dict("poll") ?? [:]).dict("question")?.string("text") ?? "Опрос"
        case "messageLocation":
            return "Геопозиция"
        case "messageVenue":
            return (content.dict("venue") ?? [:]).string("title")
        case "messageCall":
            return "Звонок"
        case "messageUnsupported":
            return "Неподдерживаемое сообщение"
        default:
            return ""
        }
    }

    private static func photoInfo(from content: [String: Any]) -> (fileId: Int, width: Int, height: Int)? {
        guard content.string("@type") == "messagePhoto" else { return nil }
        let sizes = (content.dict("photo") ?? [:]).array("sizes")
        guard let best = sizes.last else { return nil }
        let fileId = (best.dict("photo") ?? [:]).int("id")
        guard fileId > 0 else { return nil }
        return (fileId, best.int("width"), best.int("height"))
    }
}

// MARK: - Пользователь

struct UserProfile: Equatable, Identifiable {
    var id: Int64 = 0
    var firstName: String = ""
    var lastName: String = ""
    var username: String = ""
    var phone: String = ""
    var photoFileId: Int?
    var photoPath: String?

    var displayName: String {
        let combined = "\(firstName) \(lastName)".trimmingCharacters(in: .whitespaces)
        return combined.isEmpty ? (username.isEmpty ? "Аккаунт" : "@\(username)") : combined
    }

    var initials: String {
        let words = displayName.split(separator: " ").prefix(2)
        return String(words.compactMap { $0.first }).uppercased()
    }

    static func from(_ json: [String: Any]) -> UserProfile {
        let photo = (json.dict("profile_photo") ?? [:])
        let fileId = (photo.dict("small") ?? [:]).int("id")
        return UserProfile(
            id: json.int64("id"),
            firstName: json.string("first_name"),
            lastName: json.string("last_name"),
            username: ((json.dict("usernames") ?? [:])["active_usernames"] as? [String])?.first ?? json.string("username"),
            phone: json.string("phone_number"),
            photoFileId: fileId > 0 ? fileId : nil
        )
    }
}

struct TelegramSession: Identifiable {
    let id: Int64
    let isCurrent: Bool
    let device: String
    let application: String
    let lastActive: Date

    init(_ json: [String: Any]) {
        id = json.int64("id")
        isCurrent = json.bool("is_current")
        device = json.string("device_model")
        application = json.string("application_name") + " " + json.string("application_version")
        lastActive = Date(timeIntervalSince1970: TimeInterval(json.int64("last_active_date")))
    }
}

// MARK: - Ответ на сообщение

struct ReplyTarget: Identifiable, Equatable {
    let id: Int64
    let sender: String
    let preview: String
}

// MARK: - Архив удалённых

/// Хранит удалённые сообщения на диске, чтобы показать их после перезапуска.
final class DeletedStore {
    static let shared = DeletedStore()

    private struct Record: Codable {
        let id: Int64
        let chatId: Int64
        let text: String
        let date: Double
        let isOutgoing: Bool
        let senderName: String?
        let kind: String
        let deletedAt: Double
    }

    private(set) var tombstones: [Int64: [MessageItem]] = [:]
    private let fileURL: URL

    private init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)
        fileURL = support.appendingPathComponent("tghost-deleted.json")
        load()
    }

    var totalCount: Int {
        tombstones.values.reduce(0) { $0 + $1.count }
    }

    func tombstones(for chatId: Int64) -> [MessageItem] {
        tombstones[chatId] ?? []
    }

    func isDeleted(_ messageId: Int64, chatId: Int64) -> Bool {
        tombstones[chatId]?.contains { $0.id == messageId } ?? false
    }

    func remember(_ item: MessageItem) -> MessageItem {
        var tombstone = item
        tombstone.isDeleted = true
        tombstone.deletedDate = Date()
        tombstone.photoPath = item.photoPath

        var items = tombstones[item.chatId] ?? []
        items.removeAll { $0.id == item.id }
        items.append(tombstone)
        items.sort { $0.id < $1.id }
        if items.count > 500 {
            items.removeFirst(items.count - 500)
        }
        tombstones[item.chatId] = items
        persist()
        return tombstone
    }

    func removeAll() {
        tombstones.removeAll()
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let records = try? JSONDecoder().decode([Record].self, from: data) else { return }
        var result: [Int64: [MessageItem]] = [:]
        for record in records {
            let item = MessageItem(
                id: record.id,
                chatId: record.chatId,
                text: record.text,
                isOutgoing: record.isOutgoing,
                date: Date(timeIntervalSince1970: record.date),
                kind: MessageItem.Kind(rawValue: record.kind) ?? .text,
                senderName: record.senderName,
                senderId: nil,
                replyToId: nil,
                replyPreview: nil,
                replySender: nil,
                isDeleted: true,
                deletedDate: Date(timeIntervalSince1970: record.deletedAt),
                photoFileId: nil,
                photoPath: nil
            )
            result[record.chatId, default: []].append(item)
        }
        for key in result.keys {
            result[key]?.sort { $0.id < $1.id }
        }
        tombstones = result
    }

    private func persist() {
        let records = tombstones.values.flatMap { items in
            items.map {
                Record(
                    id: $0.id,
                    chatId: $0.chatId,
                    text: $0.text,
                    date: $0.date.timeIntervalSince1970,
                    isOutgoing: $0.isOutgoing,
                    senderName: $0.senderName,
                    kind: $0.kind.rawValue,
                    deletedAt: ($0.deletedDate ?? Date()).timeIntervalSince1970
                )
            }
        }
        guard let data = try? JSONEncoder().encode(records) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

struct TextSendReceipt: Equatable {
    let id: UUID
    let chatId: Int64
    let text: String
}
