import Foundation
import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    enum Stage: Equatable {
        case booting
        case waitPhone
        case waitCode
        case waitPassword
        case ready
        case failed(String)
    }

    // MARK: Published state

    @Published private(set) var stage: Stage = .booting
    @Published private(set) var chats: [ChatSummary] = []
    @Published private(set) var messages: [MessageItem] = []
    @Published private(set) var currentChat: ChatSummary?
    @Published private(set) var myName: String = ""
    @Published var ghostMode = true
    @Published var hideOnline = true
    @Published var statusNote: String?
    @Published var errorText: String?
    @Published var isSending = false

    // MARK: Device identity (по требованию проекта — Android)

    let deviceModel = "Android"
    let systemVersion = "Android 14"
    let appVersion = "TGhost 0.1.0"

    // MARK: Private

    private let engine = TDEngine()
    private var chatStore: [Int64: ChatSummary] = [:]
    private var historyStore: [Int64: [MessageItem]] = [:]
    private var pendingPhone = ""

    init() {
        engine.onUpdate = { [weak self] update in
            Task { @MainActor in self?.handle(update) }
        }
        engine.onResult = { [weak self] extra, result in
            Task { @MainActor in self?.handleResult(extra, result) }
        }
        engine.start()
    }

    // MARK: Authorization

    func requestCode(phone: String) {
        let trimmed = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6 else {
            errorText = "Введите номер в формате +7…"
            return
        }
        pendingPhone = trimmed
        errorText = nil
        engine.send([
            "@type": "setAuthenticationPhoneNumber",
            "phone_number": trimmed
        ])
    }

    func submitCode(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        errorText = nil
        engine.send([
            "@type": "checkAuthenticationCode",
            "code": trimmed
        ])
    }

    func submitPassword(_ password: String) {
        errorText = nil
        engine.send([
            "@type": "checkAuthenticationPassword",
            "password": password
        ])
    }

    func logout() {
        engine.send(["@type": "logOut"])
    }

    // MARK: Chats

    func loadChats() {
        engine.send([
            "@type": "getChats",
            "chat_list": ["@type": "chatListMain"],
            "limit": 100,
            "@extra": "chats"
        ])
    }

    func open(_ chat: ChatSummary) {
        currentChat = chat
        messages = historyStore[chat.id] ?? []
        loadHistory(chatId: chat.id)
        markViewedLocally(chatId: chat.id)
        hideOnlineIfNeeded()
    }

    func closeChat() {
        currentChat = nil
        messages = []
    }

    func sendMessage(_ text: String) {
        guard let chat = currentChat else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSending = true
        engine.send([
            "@type": "sendMessage",
            "chat_id": chat.id,
            "input_message_content": [
                "@type": "inputMessageText",
                "text": ["@type": "formattedText", "text": trimmed]
            ],
            "@extra": "send:\(chat.id)"
        ])
    }

    // MARK: Ghost controls

    func hideOnlineIfNeeded() {
        guard hideOnline else { return }
        engine.send([
            "@type": "setOption",
            "name": "online",
            "value": ["@type": "optionValueBoolean", "value": false]
        ])
    }

    func applyGhostSettings() {
        hideOnlineIfNeeded()
        statusNote = ghostMode ? "Ghost: чтение без отметок" : "Ghost выключен"
    }

    // MARK: Incoming

    private func handle(_ update: [String: Any]) {
        switch update.string("@type") {
        case "updateAuthorizationState":
            handleAuthorization(update.dict("authorization_state") ?? [:])

        case "updateNewChat":
            guard let chat = update.dict("chat") else { return }
            upsertChat(chat)

        case "updateChatLastMessage":
            let id = update.int64("chat_id")
            guard var summary = chatStore[id], let last = update.dict("last_message") else { return }
            if let item = MessageItem.from(last) {
                summary.lastText = preview(item)
                summary.lastDate = item.date
            }
            chatStore[id] = summary
            publishChats()

        case "updateNewMessage":
            guard let message = update.dict("message"),
                  let item = MessageItem.from(message) else { return }
            historyStore[item.chatId, default: []].append(item)
            if currentChat?.id == item.chatId {
                messages.append(item)
            }
            if var summary = chatStore[item.chatId] {
                summary.lastText = preview(item)
                summary.lastDate = item.date
                if !item.isOutgoing && currentChat?.id != item.chatId {
                    summary.unreadCount += 1
                }
                chatStore[item.chatId] = summary
                publishChats()
            }
            if ghostMode {
                // Отмечаем только у себя: отправитель НЕ увидит «прочитано».
                markViewedLocally(chatId: item.chatId)
            }

        case "updateChatReadInbox":
            let id = update.int64("chat_id")
            guard var summary = chatStore[id] else { return }
            summary.unreadCount = update.int("unread_count")
            chatStore[id] = summary
            publishChats()

        case "updateUser":
            if let user = update.dict("user"), user.int64("id") == myId {
                let first = user.string("first_name")
                let last = user.string("last_name")
                myName = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
            }

        default:
            break
        }
    }

    private func handleAuthorization(_ state: [String: Any]) {
        switch state.string("@type") {
        case "authorizationStateWaitTdlibParameters":
            sendTdlibParameters()

        case "authorizationStateWaitPhoneNumber":
            stage = .waitPhone

        case "authorizationStateWaitCode":
            stage = .waitCode

        case "authorizationStateWaitPassword":
            stage = .waitPassword

        case "authorizationStateReady":
            stage = .ready
            applyGhostSettings()
            loadChats()
            engine.send([
                "@type": "getMe",
                "@extra": "me"
            ])

        case "authorizationStateLoggingOut":
            statusNote = "Выход…"

        case "authorizationStateClosed":
            stage = .failed("Сессия закрыта")

        default:
            break
        }
    }

    private func sendTdlibParameters() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let database = support.appendingPathComponent("tgdb", isDirectory: true)
        let files = support.appendingPathComponent("tgfiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: database, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)

        engine.send([
            "@type": "setTdlibParameters",
            "api_id": Secrets.apiId,
            "api_hash": Secrets.apiHash,
            "database_directory": database.path,
            "files_directory": files.path,
            "database_encryption_key": "",
            "use_file_database": true,
            "use_chat_info_database": true,
            "use_message_database": true,
            "use_secret_chats": false,
            "system_language_code": "en",
            "device_model": deviceModel,
            "system_version": systemVersion,
            "application_version": appVersion,
            "enable_storage_optimizer": true,
            "ignore_file_names": false
        ])
    }

    private func loadHistory(chatId: Int64) {
        engine.send([
            "@type": "getChatHistory",
            "chat_id": chatId,
            "from_message_id": 0,
            "offset": 0,
            "limit": 60,
            "only_local": false,
            "@extra": "history:\(chatId)"
        ])
    }

    private func markViewedLocally(chatId: Int64) {
        let items = historyStore[chatId] ?? []
        guard !items.isEmpty else { return }
        let ids = items.suffix(30).map(\.id)
        engine.send([
            "@type": "viewMessages",
            "chat_id": chatId,
            "message_ids": ids,
            // false = отметить прочитанным только у себя, без отчёта отправителю
            "force_read": !ghostMode,
            "@extra": "viewed"
        ])
        if var summary = chatStore[chatId] {
            summary.unreadCount = 0
            chatStore[chatId] = summary
            publishChats()
        }
    }

    private var myId: Int64 {
        if let value = UserDefaults.standard.object(forKey: "tghost.myId") as? NSNumber {
            return value.int64Value
        }
        return 0
    }

    // MARK: Responses

    private func handleResult(_ extra: String, _ result: [String: Any]) {
        if result.string("@type") == "error" {
            let text = result.string("message")
            errorText = text
            if extra.hasPrefix("send:") { isSending = false }
            return
        }

        if extra.hasPrefix("chat:") {
            upsertChat(result)
        } else if extra == "chats" {
            result.int64Array("chat_ids").forEach { id in
                engine.send([
                    "@type": "getChat",
                    "chat_id": id,
                    "@extra": "chat:\(id)"
                ])
            }
        } else if extra.hasPrefix("history:") {
            let chatId = Int64(extra.dropFirst("history:".count)) ?? 0
            let items = result.array("messages").compactMap(MessageItem.from).sorted { $0.id < $1.id }
            historyStore[chatId] = items
            if currentChat?.id == chatId {
                messages = items
            }
            if ghostMode {
                markViewedLocally(chatId: chatId)
            }
        } else if extra.hasPrefix("send:") {
            isSending = false
            if let message = MessageItem.from(result) {
                historyStore[message.chatId, default: []].append(message)
                if currentChat?.id == message.chatId {
                    messages.append(message)
                }
            }
        } else if extra == "me" {
            myIdStore(result.int64("id"))
            let first = result.string("first_name")
            let last = result.string("last_name")
            myName = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
        }
    }

    private func myIdStore(_ id: Int64) {
        UserDefaults.standard.set(NSNumber(value: id), forKey: "tghost.myId")
    }

    // MARK: Store

    private func upsertChat(_ json: [String: Any]) {
        let id = json.int64("id")
        guard id != 0 else { return }

        let last = json.dict("last_message")
        let previewItem = last.flatMap(MessageItem.from)

        let summary = ChatSummary(
            id: id,
            title: json.string("title").isEmpty ? "Chat \(id)" : json.string("title"),
            unreadCount: json.int("unread_count"),
            lastText: previewItem.map(preview) ?? "",
            lastDate: previewItem?.date,
            order: json.int64("order")
        )
        chatStore[id] = summary
        publishChats()
    }

    private func publishChats() {
        chats = chatStore.values.sorted { lhs, rhs in
            if lhs.order == rhs.order { return lhs.id > rhs.id }
            return lhs.order > rhs.order
        }
    }

    private func preview(_ item: MessageItem) -> String {
        switch item.kind {
        case .text: return item.text
        case .photo: return "📷 Фото"
        case .video: return "🎬 Видео"
        case .voice: return "🎤 Голосовое"
        case .sticker: return "🙂 Стикер"
        case .document: return "📎 Документ"
        case .other: return "Сообщение"
        }
    }
}
