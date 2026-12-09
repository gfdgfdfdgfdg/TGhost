import Foundation
import UIKit

enum ChatConnectionState: Equatable {
    case connecting
    case ready
    case updating
    case waitingForNetwork
    case connectingToProxy
    case unknown
}

enum ChatListState: Equatable {
    case loading
    case ready
    case empty
    case error(String)
    case offline
}

struct PrivacySettingInfo: Identifiable {
    let key: String
    let type: String
    let title: String
    let id: String
}

enum PrivacySettingsCatalog {
    static let all: [PrivacySettingInfo] = [
        PrivacySettingInfo(key: "status", type: "userPrivacySettingShowStatus", title: "Кто видит мой статус", id: "status"),
        PrivacySettingInfo(key: "photo", type: "userPrivacySettingShowProfilePhoto", title: "Кто видит фото профиля", id: "photo"),
        PrivacySettingInfo(key: "phone", type: "userPrivacySettingShowPhoneNumber", title: "Кто видит номер телефона", id: "phone"),
        PrivacySettingInfo(key: "bio", type: "userPrivacySettingShowBio", title: "Кто видит bio", id: "bio"),
        PrivacySettingInfo(key: "calls", type: "userPrivacySettingAllowCalls", title: "Кто может звонить", id: "calls"),
        PrivacySettingInfo(key: "peerToPeer", type: "userPrivacySettingAllowPeerToPeerCalls", title: "Peer-to-peer звонки", id: "peerToPeer"),
        PrivacySettingInfo(key: "invites", type: "userPrivacySettingAllowChatInvites", title: "Кто может добавлять в группы", id: "invites"),
        PrivacySettingInfo(key: "findingByPhone", type: "userPrivacySettingAllowFindingByPhoneNumber", title: "Поиск по номеру телефона", id: "findingByPhone"),
        PrivacySettingInfo(key: "forwarded", type: "userPrivacySettingShowLinkInForwardedMessages", title: "Ссылка на аккаунт в пересылках", id: "forwarded"),
        PrivacySettingInfo(key: "birthdate", type: "userPrivacySettingShowBirthdate", title: "Кто видит дату рождения", id: "birthdate"),
    ]
}

enum PrivacyLevel: String, CaseIterable, Identifiable {
    case everyone
    case contacts
    case nobody
    case custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .everyone: return "Все"
        case .contacts: return "Мои контакты"
        case .nobody: return "Никто"
        case .custom: return "Индивидуально"
        }
    }
}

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

    // MARK: - Состояние

    @Published private(set) var stage: Stage = .booting
    @Published private(set) var chats: [ChatSummary] = []
    @Published private(set) var chatsLoaded = false
    @Published private(set) var chatsLoading = true
    @Published private(set) var chatListError: String?
    @Published private(set) var chatListDiagnosticLines: [String] = []
    @Published private(set) var chatConnectionState: ChatConnectionState = .connecting
    @Published private(set) var messages: [MessageItem] = []
    @Published private(set) var currentChat: ChatSummary?
    @Published private(set) var profile = UserProfile()
    @Published private(set) var viewedProfile: UserProfile?
    @Published private(set) var viewedProfileLoading = false
    @Published private(set) var viewedProfileError: String?
    @Published private(set) var privacyLevels: [String: PrivacyLevel] = [:]
    @Published private(set) var blockedUsers: [UserProfile] = []
    @Published private(set) var searchResults: [ChatSummary] = []
    @Published private(set) var messageSearchResults: [MessageItem] = []
    @Published private(set) var inChatSearchResults: [MessageItem] = []
    @Published private(set) var chatFolders: [ChatFolderSummary] = []
    @Published private(set) var starCount: Int64 = 0
    @Published private(set) var starsLoaded = false
    @Published private(set) var reportOptions: [TelegramReportOption] = []
    @Published private(set) var reportTitle = ""
    @Published private(set) var reportComplete = false
    @Published private(set) var reportNeedsMessages = false
    @Published private(set) var reportNeedsText = false
    @Published private(set) var reportTextOptional = false
    @Published private(set) var reportOptionId = ""
    @Published private(set) var deletedCount = 0
    @Published private(set) var connectionText = "Подключение…"
    @Published private(set) var typingText: String?
    @Published private(set) var loadingHistory = false
    @Published private(set) var hasMoreHistory = true
    @Published var errorText: String?
    @Published var notice: String?
    @Published var isSending = false
    @Published private(set) var textSendReceipt: TextSendReceipt?
    @Published private(set) var textSendFailure: TextSendReceipt?
    private var pendingTexts: [String: (chatId: Int64, text: String)] = [:]
    private var pendingTextByMessageId: [Int64: TextSendReceipt] = [:]
    @Published var replyTarget: ReplyTarget?
    @Published private(set) var customEmojiPaths: [Int64: String] = [:]
    @Published private(set) var contacts: [UserProfile] = []
    @Published private(set) var contactsLoaded = false
    @Published private(set) var selectedContactChat: ChatSummary?
    @Published private(set) var sessions: [TelegramSession] = []
    @Published private(set) var sessionsLoaded = false
    @Published private(set) var libraryVersion = "Ожидание TDLib"
    private var contactIds: Set<Int64> = []

    var myUserId: Int64 { myId }

    var chatListDiagnosticReport: String {
        [
            "stage=\(String(describing: stage))",
            "connection=\(String(describing: chatConnectionState))",
            "chatsLoading=\(chatsLoading) chatsLoaded=\(chatsLoaded)",
            "known=\(chatStore.count) visible=\(chats.count)",
            "ordersPositive=\(chatStore.values.filter { $0.order > 0 }.count)",
            "orderZero=\(chatStore.values.filter { $0.order == 0 }.count)",
            "orderNegative=\(chatStore.values.filter { $0.order < 0 }.count)",
            "error=\(chatListError ?? "none")",
            "lastEvents=" + chatListDiagnosticLines.suffix(30).joined(separator: "\n")
        ].joined(separator: "\n")
    }

    var chatListState: ChatListState {
        if !chats.isEmpty { return .ready }
        if let chatListError, !chatListError.isEmpty { return .error(chatListError) }
        if chatsLoading { return .loading }
        if chatConnectionState == .waitingForNetwork { return .offline }
        if chatsLoaded { return .empty }
        return .loading
    }

    let ghost = GhostSettings.shared
    let deviceModel = "iPhone"
    let systemVersion = UIDevice.current.systemVersion
    let appVersion = "GHOSTGRAM 0.2.2"

    private let engine = TDEngine()
    private var chatStore: [Int64: ChatSummary] = [:]
    private var historyStore: [Int64: [MessageItem]] = [:]
    private var userCache: [Int64: UserProfile] = [:]
    private var requestedUsers: Set<Int64> = []
    private var pendingSearchIds: Set<Int64> = []
    private var fileOwners: [Int: (chatId: Int64, messageId: Int64)] = [:]
    private var chatPhotoOwners: [Int: Int64] = [:]
    private var userPhotoOwners: [Int: Int64] = [:]
    private var customEmojiFileOwners: [Int: Int64] = [:]
    private var requestedCustomEmoji: Set<Int64> = []
    private var notificationSettingsStore: [Int64: [String: Any]] = [:]
    private var viewedProfileId: Int64?
    private var storageContinuations: [String: CheckedContinuation<String, Never>] = [:]
    private var openedChatId: Int64?
    private var chatDrafts: [String: String] = [:]
    private var pendingPhone = ""
    private var parametersSent = false
    private var myId: Int64 = 0
    private var applicationActive = true
    private var typingTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var searchGeneration = UUID().uuidString
    private var readOutbox: [Int64: Int64] = [:]
    private var historyRequests: [Int64: String] = [:]
    private var chatListGeneration = 0
    private var lastTypingSent = Date.distantPast
    private var locallyReadChats: Set<Int64> = []

    private enum Key {
        static let localRead = "tghost.locallyReadChats"
        static let drafts = "tghost.chatDrafts"
    }

    // MARK: - Init

    init() {
        loadLocalRead()
        loadDrafts()
        deletedCount = 0
        engine.onUpdate = { [weak self] update in
            DispatchQueue.main.async { self?.handle(update) }
        }
        engine.onResult = { [weak self] extra, result in
            DispatchQueue.main.async { self?.handleResult(extra, result) }
        }
        engine.start()
    }

    // MARK: - Авторизация

    func requestCode(phone: String) {
        let trimmed = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6 else {
            errorText = "Введите номер в международном формате, например +7 999 000-00-00"
            return
        }
        pendingPhone = trimmed
        errorText = nil
        engine.send([
            "@type": "setAuthenticationPhoneNumber",
            "phone_number": trimmed,
            "@extra": "auth:phone"
        ])
    }

    func submitCode(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        errorText = nil
        engine.send([
            "@type": "checkAuthenticationCode",
            "code": trimmed,
            "@extra": "auth:code"
        ])
    }

    func submitPassword(_ password: String) {
        guard !password.isEmpty else { return }
        errorText = nil
        engine.send([
            "@type": "checkAuthenticationPassword",
            "password": password,
            "@extra": "auth:password"
        ])
    }

    func logout() {
        engine.send(["@type": "logOut", "@extra": "auth:logout"])
    }

    // MARK: - Чаты

    func loadChats() {
        chatListGeneration += 1
        let generation = chatListGeneration
        chatsLoading = true
        chatListError = nil
        recordChatListDiagnostic("loadChats requested generation=\(generation)")
        // First expose chats TDLib has already cached; then request more from server.
        fetchLoadedChats(generation: generation)
        requestChatListPage(generation: generation, page: 0)
    }

    private func recordChatListDiagnostic(_ message: String) {
        let safe = message.replacingOccurrences(of: "\n", with: " ")
        chatListDiagnosticLines.append(safe)
        if chatListDiagnosticLines.count > 60 { chatListDiagnosticLines.removeFirst(chatListDiagnosticLines.count - 60) }
    }

    private func requestChatListPage(generation: Int, page: Int) {
        engine.send([
            "@type": "loadChats",
            "chat_list": ["@type": ChatListLogic.mainListType],
            "limit": 100,
            "@extra": "loadChats:\(generation):\(page)"
        ])
    }

    private func fetchLoadedChats(generation: Int) {
        engine.send([
            "@type": "getChats",
            "chat_list": ["@type": ChatListLogic.mainListType],
            "limit": 500,
            "@extra": "chats:\(generation)"
        ])
    }

    func loadContacts() {
        engine.send(["@type": "getContacts", "@extra": "contacts"])
    }

    func openContact(_ user: UserProfile) {
        selectedContactChat = nil
        engine.send(["@type": "createPrivateChat", "user_id": user.id,
                     "force": false, "@extra": "contactChat"])
    }

    func openUserProfile(_ id: Int64) {
        guard id > 0 else { return }
        viewedProfileId = id
        viewedProfile = userCache[id]
        viewedProfileLoading = true
        viewedProfileError = nil
        engine.send(["@type": "getUser", "user_id": id, "@extra": "profile:\(id)"])
        engine.send(["@type": "getUserFullInfo", "user_id": id, "@extra": "profileFull:\(id)"])
        if let fileId = viewedProfile?.photoFileId, viewedProfile?.photoPath == nil {
            userPhotoOwners[fileId] = id
            downloadFile(fileId, chatId: 0)
        }
    }

    func openPrivateChatWithUser(_ id: Int64) {
        guard id > 0 else { return }
        selectedContactChat = nil
        engine.send(["@type": "createPrivateChat", "user_id": id, "force": false, "@extra": "contactChat"])
    }

    func loadPrivacySettings() {
        for setting in PrivacySettingsCatalog.all {
            engine.send(["@type": "getUserPrivacySettingRules", "setting": ["@type": setting.type], "@extra": "privacy:\(setting.key)"])
        }
    }

    func setPrivacy(settingType: String, key: String, level: PrivacyLevel) {
        guard level != .custom else { return }
        let ruleType: String
        switch level {
        case .everyone: ruleType = "userPrivacySettingRuleAllowAll"
        case .contacts: ruleType = "userPrivacySettingRuleAllowContacts"
        case .nobody: ruleType = "userPrivacySettingRuleRestrictAll"
        case .custom: return
        }
        privacyLevels[key] = level
        engine.send([
            "@type": "setUserPrivacySettingRules",
            "setting": ["@type": settingType],
            "rules": ["@type": "userPrivacySettingRules", "rules": [["@type": ruleType]]],
            "@extra": "privacySet:\(key)"
        ])
    }

    func setBlocked(userId: Int64, blocked: Bool) {
        guard userId > 0, userId != myId else { return }
        engine.send([
            "@type": "setMessageSenderBlockList",
            "sender_id": ["@type": "messageSenderUser", "user_id": userId],
            "block_list": blocked ? ["@type": "blockListMain"] : NSNull(),
            "@extra": "blockUser:\(userId):\(blocked)"
        ])
        if var user = viewedProfile, user.id == userId { user.isBlocked = blocked; viewedProfile = user }
        if blocked, let user = userCache[userId] { blockedUsers.append(user); blockedUsers.sort { $0.displayName < $1.displayName } }
        if !blocked { blockedUsers.removeAll { $0.id == userId } }
    }

    func loadBlockedUsers() {
        engine.send([
            "@type": "getBlockedMessageSenders",
            "block_list": ["@type": "blockListMain"],
            "offset": 0,
            "limit": 100,
            "@extra": "blockedUsers"
        ])
    }

    func importContact(phone: String, firstName: String, lastName: String, sharePhoneNumber: Bool = false) {
        let trimmedPhone = phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedFirst = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPhone.isEmpty, !trimmedFirst.isEmpty else {
            errorText = "Укажите номер и имя контакта"
            return
        }
        engine.send([
            "@type": "importContacts",
            "contacts": [[
                "@type": "importedContact",
                "phone_number": trimmedPhone,
                "first_name": trimmedFirst,
                "last_name": lastName.trimmingCharacters(in: .whitespacesAndNewlines),
                "note": NSNull()
            ]],
            "@extra": "contactsAdd"
        ])
        // `sharePhoneNumber` applies only to addContact for an existing user; importContacts uses Telegram's own privacy flow.
        _ = sharePhoneNumber
    }

    func addExistingContact(userId: Int64, phone: String = "", firstName: String, lastName: String = "", sharePhoneNumber: Bool = false) {
        guard userId > 0, !firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        engine.send([
            "@type": "addContact",
            "user_id": userId,
            "contact": [
                "@type": "importedContact",
                "phone_number": phone,
                "first_name": firstName,
                "last_name": lastName,
                "note": NSNull()
            ],
            "share_phone_number": sharePhoneNumber,
            "@extra": "contactsAdd"
        ])
    }

    func updateOwnProfile(firstName: String, lastName: String, username: String, bio: String) {
        let first = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !first.isEmpty else { errorText = "Имя не может быть пустым"; return }
        engine.send(["@type": "setName", "first_name": first, "last_name": lastName, "@extra": "profileSetName"])
        engine.send(["@type": "setUsername", "username": username.trimmingCharacters(in: .whitespacesAndNewlines), "@extra": "profileSetUsername"])
        engine.send(["@type": "setBio", "bio": bio, "@extra": "profileSetBio"])
    }

    func setProfilePhoto(_ data: Data) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tghost-profile-\(UUID().uuidString).jpg")
        do { try data.write(to: url, options: .atomic) }
        catch { errorText = "Не удалось подготовить фото профиля"; return }
        engine.send([
            "@type": "setProfilePhoto",
            "photo": ["@type": "inputChatPhotoStatic", "photo": ["@type": "inputFileLocal", "path": url.path]],
            "is_public": false,
            "@extra": "profilePhoto"
        ])
    }

    func storageStatisticsSummary() async -> String {
        await withCheckedContinuation { continuation in
            let key = UUID().uuidString
            storageContinuations[key] = continuation
            engine.send(["@type": "getStorageStatistics", "chat_limit": 50, "@extra": "storage:\(key)"])
        }
    }

    func optimizeStorage(forceClearCache: Bool = false) {
        engine.send([
            "@type": "optimizeStorage",
            "size": forceClearCache ? 0 : -1,
            "ttl": -1,
            "count": -1,
            "immunity_delay": forceClearCache ? 0 : -1,
            "file_types": [],
            "chat_ids": [],
            "exclude_chat_ids": [],
            "return_deleted_file_statistics": false,
            "chat_limit": 0,
            "@extra": "optimizeStorage"
        ])
    }

    func clearDrafts() {
        chatDrafts.removeAll()
        UserDefaults.standard.set([String: String](), forKey: Key.drafts)
        engine.send(["@type": "clearAllDraftMessages", "exclude_secret_chats": false, "@extra": "clearDrafts"])
    }

    func refreshOwnProfile() {
        engine.send(["@type": "getMe", "@extra": "me"])
    }

    func loadSessions() {
        sessionsLoaded = false
        engine.send(["@type": "getActiveSessions", "@extra": "sessions"])
    }

    func terminateSession(_ id: Int64) {
        guard sessions.contains(where: { $0.id == id && !$0.isCurrent }) else { return }
        engine.send(["@type": "terminateSession", "session_id": String(id), "@extra": "terminateSession"])
    }

    func refresh() {
        loadChats()
    }

    func setChatPinned(_ id: Int64, pinned: Bool) {
        engine.send([
            "@type": "toggleChatIsPinned",
            "chat_list": ["@type": ChatListLogic.mainListType],
            "chat_id": id,
            "is_pinned": pinned,
            "@extra": "chatPinned"
        ])
    }

    func setChatMuted(_ id: Int64, muted: Bool) {
        var settings = notificationSettingsStore[id] ?? [
            "use_default_mute_for": false,
            "mute_for": 0,
            "use_default_sound": true,
            "sound_id": 0,
            "use_default_show_preview": true,
            "show_preview": true,
            "use_default_mute_stories": true,
            "mute_stories": false,
            "use_default_story_sound": true,
            "story_sound_id": 0,
            "use_default_show_story_poster": true,
            "show_story_poster": true,
            "use_default_disable_pinned_message_notifications": true,
            "disable_pinned_message_notifications": false,
            "use_default_disable_mention_notifications": true,
            "disable_mention_notifications": false
        ]
        settings["use_default_mute_for"] = false
        settings["mute_for"] = muted ? 2_147_483_647 : 0
        notificationSettingsStore[id] = settings
        if var chat = chatStore[id] { chat.isMuted = muted; chatStore[id] = chat; publishChats() }
        engine.send(["@type": "setChatNotificationSettings", "chat_id": id, "notification_settings": settings, "@extra": "chatMuted"])
    }

    func openChat(_ chat: ChatSummary) {
        if currentChat?.id == chat.id { return }
        if let previous = openedChatId {
            engine.send(["@type": "closeChat", "chat_id": previous])
        }
        openedChatId = chat.id
        currentChat = chat
        replyTarget = nil
        typingText = nil
        hasMoreHistory = true
        publishMessages(chatId: chat.id)
        loadHistory(chatId: chat.id, fromMessageId: 0)
        markRead(chatId: chat.id)
        hideOnlineIfNeeded()
        if let fileId = chat.photoFileId, chat.photoPath == nil {
            downloadFile(fileId, chatId: chat.id)
        }
        engine.send([
            "@type": "openChat",
            "chat_id": chat.id
        ])
    }

    func closeChat(chatId: Int64? = nil) {
        if let expectedId = chatId, openedChatId != expectedId { return }
        if let id = openedChatId {
            engine.send(["@type": "closeChat", "chat_id": id])
            openedChatId = nil
        }
        currentChat = nil
        loadingHistory = false
        messages = []
        replyTarget = nil
        typingText = nil
    }

    func draft(for chatId: Int64) -> String {
        chatDrafts[String(chatId)] ?? ""
    }

    func saveDraft(_ text: String, chatId: Int64) {
        let key = String(chatId)
        if text.isEmpty { chatDrafts.removeValue(forKey: key) }
        else { chatDrafts[key] = text }
        UserDefaults.standard.set(chatDrafts, forKey: Key.drafts)
    }

    private func loadDrafts() {
        chatDrafts = UserDefaults.standard.dictionary(forKey: Key.drafts) as? [String: String] ?? [:]
    }

    func loadOlderMessages() {
        guard let chat = currentChat, hasMoreHistory, !loadingHistory else { return }
        guard let oldest = messages.first(where: { !$0.isDeleted })?.id else { return }
        loadingHistory = true
        loadHistory(chatId: chat.id, fromMessageId: oldest)
    }

    private func loadHistory(chatId: Int64, fromMessageId: Int64) {
        let request = "history:\(chatId):\(fromMessageId):\(UUID().uuidString)"
        historyRequests[chatId] = request
        if fromMessageId == 0 { loadingHistory = true }
        engine.send([
            "@type": "getChatHistory",
            "chat_id": chatId,
            "from_message_id": fromMessageId,
            "offset": 0,
            "limit": 60,
            "only_local": false,
            "@extra": request
        ])
    }

    // MARK: - Отправка

    func sendMessage(_ text: String, chatId: Int64? = nil) {
        let targetChatId = chatId ?? currentChat?.id
        guard let targetChatId else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let request = "send:\(targetChatId):\(UUID().uuidString)"
        pendingTexts[request] = (targetChatId, text)
        var payload: [String: Any] = [
            "@type": "sendMessage",
            "chat_id": targetChatId,
            "topic_id": NSNull(),
            "reply_to": NSNull(),
            "options": NSNull(),
            "reply_markup": NSNull(),
            "input_message_content": TDContent.text(trimmed),
            "@extra": request
        ]
        if currentChat?.id == targetChatId, let reply = replyTarget {
            payload["reply_to"] = TDContent.reply(to: reply.id)
        }
        isSending = true
        engine.send(payload)
        if currentChat?.id == targetChatId { replyTarget = nil }
    }

    func sendDocument(_ url: URL, caption: String = "") {
        guard let chat = currentChat else { return }
        let request = "send:\(chat.id):\(UUID().uuidString)"
        var payload: [String: Any] = [
            "@type": "sendMessage",
            "chat_id": chat.id,
            "input_message_content": TDContent.document(
                path: url.path,
                fileName: url.lastPathComponent,
                mimeType: "",
                caption: caption
            ),
            "@extra": request
        ]
        if let reply = replyTarget { payload["reply_to"] = TDContent.reply(to: reply.id) }
        isSending = true
        engine.send(payload)
        replyTarget = nil
    }

    func sendPhoto(_ data: Data, caption: String = "") {
        guard let chat = currentChat else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("tghost-\(UUID().uuidString).jpg")
        do {
            try data.write(to: url)
        } catch {
            errorText = "Не удалось подготовить фото"
            return
        }
        let image = UIImage(data: data)
        let width = max(1, Int(image?.size.width ?? 1280))
        let height = max(1, Int(image?.size.height ?? 1280))

        var payload: [String: Any] = [
            "@type": "sendMessage",
            "chat_id": chat.id,
            "input_message_content": TDContent.photo(path: url.path, width: width, height: height, caption: caption),
            "@extra": "send:\(chat.id):\(UUID().uuidString)"
        ]
        if let reply = replyTarget {
            payload["reply_to"] = TDContent.reply(to: reply.id)
        }
        isSending = true
        engine.send(payload)
        replyTarget = nil
    }

    func toggleReaction(item: MessageItem, emoji: String) {
        let reactionType = ["@type": "reactionTypeEmoji", "emoji": emoji]
        let chosen = item.reactions.contains { $0.type == "reactionTypeEmoji" && $0.emoji == emoji && $0.isChosen }
        if chosen {
            engine.send([
                "@type": "removeMessageReaction",
                "chat_id": item.chatId,
                "message_id": item.id,
                "reaction_type": reactionType,
                "@extra": "reaction"
            ])
        } else {
            engine.send([
                "@type": "addMessageReaction",
                "chat_id": item.chatId,
                "message_id": item.id,
                "reaction_type": reactionType,
                "is_big": false,
                "update_recent_reactions": true,
                "@extra": "reaction"
            ])
        }
    }

    func toggleMessagePinned(_ item: MessageItem) {
        if item.isPinned {
            engine.send(["@type": "unpinChatMessage", "chat_id": item.chatId, "message_id": item.id, "@extra": "messagePinned"])
        } else {
            engine.send([
                "@type": "pinChatMessage",
                "chat_id": item.chatId,
                "message_id": item.id,
                "disable_notification": false,
                "only_for_self": false,
                "@extra": "messagePinned"
            ])
        }
    }

    func forwardMessage(_ item: MessageItem, to targetChatId: Int64, copyOnly: Bool = true) {
        guard targetChatId != 0 else { return }
        engine.send([
            "@type": "forwardMessages",
            "chat_id": targetChatId,
            "topic_id": NSNull(),
            "from_chat_id": item.chatId,
            "message_ids": [item.id],
            "options": [
                "@type": "messageSendOptions",
                "suggested_post_info": NSNull(),
                "disable_notification": false,
                "from_background": false,
                "protect_content": false,
                "allow_paid_broadcast": false,
                "paid_message_star_count": 0,
                "update_order_of_installed_sticker_sets": false,
                "scheduling_state": NSNull(),
                "effect_id": 0,
                "sending_id": 0,
                "only_preview": false
            ],
            "send_copy": copyOnly,
            "remove_caption": false,
            "@extra": "forwardMessage"
        ])
    }

    func editMessage(_ item: MessageItem, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard item.isOutgoing, item.kind == .text, !trimmed.isEmpty else { return }
        engine.send([
            "@type": "editMessageText",
            "chat_id": item.chatId,
            "message_id": item.id,
            "reply_markup": NSNull(),
            "input_message_content": TDContent.text(trimmed),
            "@extra": "editMessage:\(item.chatId):\(item.id)"
        ])
    }

    func reportChat(_ chatId: Int64, optionId: String = "", messageIds: [Int64] = [], text: String = "") {
        reportComplete = false
        reportNeedsMessages = false
        reportNeedsText = false
        engine.send([
            "@type": "reportChat",
            "chat_id": chatId,
            "option_id": optionId,
            "message_ids": messageIds,
            "text": text,
            "@extra": "reportChat:\(chatId)"
        ])
    }

    func reportChatPhoto(_ chatId: Int64, fileId: Int, reasonType: String = "reportReasonSpam", text: String = "") {
        engine.send([
            "@type": "reportChatPhoto",
            "chat_id": chatId,
            "file_id": fileId,
            "reason": ["@type": reasonType],
            "text": text,
            "@extra": "reportChatPhoto"
        ])
    }

    func deleteMessage(_ item: MessageItem, revoke: Bool) {
        engine.send([
            "@type": "deleteMessages",
            "chat_id": item.chatId,
            "message_ids": [item.id],
            "revoke": revoke,
            "@extra": "delete:\(item.chatId):\(item.id)"
        ])
    }

    func downloadPhoto(_ item: MessageItem) { downloadMedia(item) }

    func downloadMedia(_ item: MessageItem) {
        let fileId = item.mediaFileId ?? item.photoFileId
        guard let fileId else { return }
        fileOwners[fileId] = (item.chatId, item.id)
        downloadFile(fileId, chatId: item.chatId)
    }

    func userTyping() {
        guard stage == .ready, applicationActive, let chat = currentChat else { return }
        guard !ghost.effectiveHideTyping else { return }
        let now = Date()
        guard now.timeIntervalSince(lastTypingSent) > 3 else { return }
        lastTypingSent = now
        engine.send([
            "@type": "sendChatAction",
            "chat_id": chat.id,
            "action": ["@type": "chatActionTyping"]
        ])
    }

    func requestCustomEmoji(_ ids: [Int64]) {
        let pending = Set(ids.filter { $0 > 0 && customEmojiPaths[$0] == nil && !requestedCustomEmoji.contains($0) })
        guard !pending.isEmpty else { return }
        requestedCustomEmoji.formUnion(pending)
        let batch = Array(pending.prefix(200))
        engine.send([
            "@type": "getCustomEmojiStickers",
            "custom_emoji_ids": batch.map(String.init),
            "@extra": "customEmoji"
        ])
    }

    private func registerMedia(for item: MessageItem, chatId: Int64, autoDownload: Bool) {
        let fileIds = [item.photoFileId, item.mediaFileId, item.thumbnailFileId].compactMap { $0 }.filter { $0 > 0 }
        for fileId in Set(fileIds) { fileOwners[fileId] = (chatId, item.id) }
        if let thumbnailFileId = item.thumbnailFileId, thumbnailFileId > 0 {
            downloadFile(thumbnailFileId, chatId: chatId)
        }
        let shouldDownload = autoDownload || item.kind == .sticker || item.kind == .photo
        if shouldDownload, let fileId = item.mediaFileId ?? item.photoFileId, fileId > 0 {
            downloadFile(fileId, chatId: chatId)
        }
    }

    // MARK: - Поиск

    func search(_ query: String) {
        searchTask?.cancel()
        searchGeneration = UUID().uuidString
        pendingSearchIds = []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            searchResults = []
            return
        }

        // Локальные совпадения показываем сразу.
        let lowered = trimmed.lowercased()
        searchResults = chats.filter { $0.title.lowercased().contains(lowered) }

        let generation = searchGeneration
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled, let self else { return }
            self.engine.send([
                "@type": "searchChats",
                "query": trimmed,
                "limit": 30,
                "@extra": "search:\(generation)"
            ])
        }
    }

    func searchAll(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { messageSearchResults = []; return }
        let generation = UUID().uuidString
        messageSearchResults = []
        engine.send([
            "@type": "searchMessages",
            "chat_list": ["@type": ChatListLogic.mainListType],
            "query": trimmed,
            "offset": "",
            "limit": 50,
            "filter": ["@type": "searchMessagesFilterEmpty"],
            "chat_type_filter": NSNull(),
            "min_date": 0,
            "max_date": 0,
            "@extra": "searchMessages:\(generation)"
        ])
    }

    func loadMyStars() {
        starsLoaded = false
        engine.send([
            "@type": "getStarTransactions",
            "owner_id": ["@type": "messageSenderUser", "user_id": myId],
            "subscription_id": "",
            "direction": NSNull(),
            "offset": "",
            "limit": 1,
            "@extra": "myStars"
        ])
    }

    private func applyChatFolders(_ infos: [[String: Any]]) {
        chatFolders = infos.compactMap { json in
            let id = json.int("id")
            guard id > 0 else { return nil }
            let title = ((json.dict("name") ?? [:]).dict("text") ?? [:]).string("text")
            return ChatFolderSummary(
                id: id,
                title: title.isEmpty ? "Папка" : title,
                icon: (json.dict("icon") ?? [:]).string("name"),
                pinnedChatCount: json.int64Array("pinned_chat_ids").count,
                includedChatCount: json.int64Array("included_chat_ids").count + json.int64Array("included_chats").count,
                excludedChatCount: json.int64Array("excluded_chat_ids").count
            )
        }
    }

    func searchInChat(chatId: Int64, query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { inChatSearchResults = []; return }
        inChatSearchResults = []
        engine.send([
            "@type": "searchChatMessages",
            "chat_id": chatId,
            "topic_id": NSNull(),
            "query": trimmed,
            "sender_id": NSNull(),
            "from_message_id": 0,
            "offset": 0,
            "limit": 50,
            "filter": NSNull(),
            "@extra": "searchChatMessages:\(chatId):\(UUID().uuidString)"
        ])
    }

    func clearSearch() {
        searchTask?.cancel()
        searchGeneration = UUID().uuidString
        pendingSearchIds = []
        searchResults = []
        messageSearchResults = []
        inChatSearchResults = []
        pendingSearchIds = []
    }

    // MARK: - Ghost

    func refreshPresence() {
        hideOnlineIfNeeded()
    }

    func setApplicationActive(_ active: Bool) {
        let becameActive = active && !applicationActive
        applicationActive = active
        hideOnlineIfNeeded()
        if becameActive, stage == .ready { loadChats() }
    }

    func hideOnlineIfNeeded() {
        guard stage == .ready else { return }
        engine.send([
            "@type": "setOption",
            "name": "online",
            "value": ["@type": "optionValueBoolean", "value": applicationActive && !ghost.effectiveHideOnline]
        ])
    }

    func applyGhostSettings() {
        hideOnlineIfNeeded()
        if let chat = currentChat {
            publishMessages(chatId: chat.id)
        }
        notice = ghost.masterEnabled ? "Ghost-режим включён" : "Ghost-режим выключен"
        scheduleNoticeClear()
    }

    func clearDeletedArchive() {
        DeletedStore.shared.removeAll()
        deletedCount = 0
        if let chat = currentChat {
            publishMessages(chatId: chat.id)
        }
        notice = "Архив удалённых очищен"
        scheduleNoticeClear()
    }

    // MARK: - Входящие обновления

    private func handle(_ update: [String: Any]) {
        switch update.string("@type") {
        case "updateAuthorizationState":
            handleAuthorization(update.dict("authorization_state") ?? [:])

        case "updateConnectionState":
            handleConnection(update.dict("state") ?? [:])

        case "updateNewChat":
            guard let json = update.dict("chat") else { return }
            upsertChat(json)
            recordChatListDiagnostic("updateNewChat known=\(chatStore.count) id=\(json.int64("id"))")
            requestChatPhoto(json)

        case "updateChatTitle":
            mutateChat(update.int64("chat_id")) { $0.title = update.string("title") }

        case "updateChatPhoto":
            guard let photo = update.dict("photo") else { return }
            let fileId = (photo.dict("small") ?? [:]).int("id")
            mutateChat(update.int64("chat_id")) { summary in
                summary.photoFileId = fileId > 0 ? fileId : nil
                summary.photoPath = nil
            }
            if fileId > 0 {
                chatPhotoOwners[fileId] = update.int64("chat_id")
                downloadFile(fileId, chatId: update.int64("chat_id"))
            }

        case "updateChatLastMessage":
            let chatId = update.int64("chat_id")
            guard var summary = chatStore[chatId] else { return }
            if let last = update.dict("last_message"), let item = MessageItem.from(last, chatId: chatId) {
                summary.lastText = preview(item)
                summary.lastDate = item.date
                if summary.kind == .group || summary.kind == .channel, !item.isOutgoing {
                    summary.lastSenderName = name(for: item.senderId)
                } else {
                    summary.lastSenderName = nil
                }
            } else {
                summary.lastText = ""
                summary.lastDate = nil
            }
            applyPositions(update.array("positions"), to: &summary)
            chatStore[chatId] = summary
            publishChats()

        case "updateChatPosition":
            let chatId = update.int64("chat_id")
            guard var summary = chatStore[chatId], let position = update.dict("position") else {
                recordChatListDiagnostic("updateChatPosition ignored id=\(chatId) known=\(chatStore[chatId] != nil)")
                return
            }
            if let main = ChatListLogic.mainPosition(in: [position]) {
                summary.order = main.order
                summary.isPinned = main.isPinned
                recordChatListDiagnostic("updateChatPosition id=\(chatId) order=\(summary.order) pinned=\(summary.isPinned)")
            }
            chatStore[chatId] = summary
            publishChats()

        case "updateChatReadOutbox":
            let id = update.int64("chat_id")
            readOutbox[id] = update.int64("last_read_outbox_message_id")
            if currentChat?.id == id { publishMessages(chatId: id) }

        case "updateChatReadInbox":
            let chatId = update.int64("chat_id")
            guard var summary = chatStore[chatId] else { return }
            if ghost.effectiveReadReceiptsOff, locallyReadChats.contains(chatId) {
                summary.unreadCount = 0
            } else {
                summary.unreadCount = update.int("unread_count")
            }
            chatStore[chatId] = summary
            publishChats()

        case "updateChatUnreadMentionCount":
            break

        case "updateChatNotificationSettings":
            let chatId = update.int64("chat_id")
            let settings = update.dict("notification_settings") ?? [:]
            notificationSettingsStore[chatId] = settings
            if var summary = chatStore[chatId] {
                summary.isMuted = !settings.bool("use_default_mute_for") && settings.int("mute_for") > 0
                chatStore[chatId] = summary
                publishChats()
            }

        case "updateChatAddedToList", "updateChatRemovedFromList":
            break

        case "updateChatFolders":
            applyChatFolders(update.array("chat_folders"))

        case "updateNewMessage":
            guard let json = update.dict("message"),
                  var item = MessageItem.from(json) else { return }
            item.senderName = name(for: item.senderId)
            insertMessage(item)
            if !item.isOutgoing {
                ensureUser(item.senderId)
            }
            if item.chatId != currentChat?.id {
                locallyReadChats.remove(item.chatId)
            }
            registerMedia(for: item, chatId: item.chatId, autoDownload: ghost.autoDownloadMedia)
            bumpChat(with: item)
            sendTypingReadIfNeeded(chatId: item.chatId)

        case "updateMessageContent":
            let chatId = update.int64("chat_id")
            let messageId = update.int64("message_id")
            guard let content = update.dict("new_content"),
                  let document = messageDocument(chatId: chatId, messageId: messageId, content: content) else { return }
            replaceMessage(document, chatId: chatId, messageId: messageId)

        case "updateMessageEdited":
            let chatId = update.int64("chat_id")
            let messageId = update.int64("message_id")
            mutateMessage(chatId: chatId, messageId: messageId) { $0.isEdited = true }

        case "updateMessageIsPinned":
            mutateMessage(chatId: update.int64("chat_id"), messageId: update.int64("message_id")) { $0.isPinned = update.bool("is_pinned") }

        case "updateMessageReactions":
            let chatId = update.int64("chat_id")
            let messageId = update.int64("message_id")
            let reactions = update.array("reactions").map { reaction -> MessageReaction in
                let type = reaction.dict("type") ?? [:]
                return MessageReaction(
                    type: type.string("@type"),
                    emoji: type.string("emoji"),
                    customEmojiId: type.int64("custom_emoji_id"),
                    totalCount: reaction.int("total_count"),
                    isChosen: reaction.bool("is_chosen")
                )
            }
            mutateMessage(chatId: chatId, messageId: messageId) { $0.reactions = reactions }

        case "updateDeleteMessages":
            handleDeleted(update)

        case "updateMessageSendSucceeded":
            let oldId = update.int64("old_message_id")
            _ = pendingTextByMessageId.removeValue(forKey: oldId)
            guard let json = update.dict("message"),
                  let item = MessageItem.from(json) else { return }
            insertMessage(item, replacing: oldId)
            isSending = false
            bumpChat(with: item)
            registerMedia(for: item, chatId: item.chatId, autoDownload: true)

        case "updateMessageSendFailed":
            let oldId = update.int64("old_message_id")
            let pendingReceipt = pendingTextByMessageId.removeValue(forKey: oldId)
            if let json = update.dict("message"), var item = MessageItem.from(json) {
                item.sendFailed = true
                item.isPending = false
                insertMessage(item, replacing: oldId)
                if pendingReceipt == nil {
                    textSendFailure = TextSendReceipt(id: UUID(), chatId: item.chatId, text: item.text)
                }
            }
            if let pendingReceipt { textSendFailure = pendingReceipt }
            errorText = "Не удалось отправить сообщение. Черновик восстановлен; повторите отправку."
            isSending = false

        case "updateFile":
            handleFile(update)

        case "updateChatAction":
            handleChatAction(update)

        case "updateUser":
            guard let json = update.dict("user") else { return }
            var user = UserProfile.from(json)
            if let existing = userCache[user.id] {
                user.photoPath = existing.photoPath ?? user.photoPath
                user.photoFileId = user.photoFileId ?? existing.photoFileId
                user.bio = existing.bio
                user.isBlocked = existing.isBlocked
                user.canBeCalled = existing.canBeCalled
                user.supportsVideoCalls = existing.supportsVideoCalls
                user.commonChatCount = existing.commonChatCount
                user.personalChatId = existing.personalChatId
            }
            userCache[user.id] = user
            if user.id == myId { profile = user }
            applyUserName(user)
            if let fileId = user.photoFileId {
                userPhotoOwners[fileId] = user.id
                downloadFile(fileId, chatId: 0)
            }

        case "updateUserStatus":
            break

        case "updateOption":
            break

        default:
            break
        }
    }

    // MARK: - Авторизация / соединение

    private func handleAuthorization(_ state: [String: Any]) {
        switch state.string("@type") {
        case "authorizationStateWaitTdlibParameters":
            sendTdlibParameters()

        case "authorizationStateWaitPhoneNumber":
            stage = .waitPhone
            errorText = nil

        case "authorizationStateWaitCode":
            stage = .waitCode
            errorText = nil

        case "authorizationStateWaitPassword":
            stage = .waitPassword
            errorText = nil

        case "authorizationStateWaitOtherDeviceConfirmation":
            stage = .waitCode
            notice = "Подтверди вход в официальном Telegram"
            scheduleNoticeClear()

        case "authorizationStateReady":
            stage = .ready
            loadChats()
            engine.send(["@type": "getMe", "@extra": "me"])
            hideOnlineIfNeeded()
            engine.send([
                "@type": "setOption",
                "name": "notification_group_count_max",
                "value": ["@type": "optionValueInteger", "value": 0]
            ])

        case "authorizationStateLoggingOut":
            connectionText = "Выход…"

        case "authorizationStateClosed":
            stage = .failed("Сессия закрыта. Перезапустите приложение для входа.")
            chats = []; messages = []; contacts = []; profile = UserProfile()
            chatStore.removeAll(); historyStore.removeAll(); userCache.removeAll()

        default:
            break
        }
    }

    private func handleConnection(_ state: [String: Any]) {
        let type = state.string("@type")
        switch type {
        case "connectionStateReady":
            connectionText = "Подключено"
            chatConnectionState = .ready
            if stage == .ready { loadChats() }
        case "connectionStateConnecting":
            connectionText = "Подключение…"
            chatConnectionState = .connecting
        case "connectionStateUpdating":
            connectionText = "Обновление…"
            chatConnectionState = .updating
        case "connectionStateWaitingForNetwork":
            connectionText = "Ожидание сети"
            chatConnectionState = .waitingForNetwork
            chatsLoading = false
            if chats.isEmpty { chatListError = nil }
        case "connectionStateConnectingToProxy":
            connectionText = "Прокси…"
            chatConnectionState = .connectingToProxy
        default:
            connectionText = "Соединение"
            chatConnectionState = .unknown
        }
    }

    private func sendTdlibParameters() {
        guard !parametersSent else { return }
        parametersSent = true

        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let database = support.appendingPathComponent("tgdb", isDirectory: true)
        let files = support.appendingPathComponent("tgfiles", isDirectory: true)
        try? FileManager.default.createDirectory(at: database, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)

        engine.send([
            "@type": "setTdlibParameters",
            "@extra": "parameters",
            "api_id": Secrets.apiId,
            "api_hash": Secrets.apiHash,
            "database_directory": database.path,
            "files_directory": files.path,
            "database_encryption_key": "",
            "use_file_database": true,
            "use_chat_info_database": true,
            "use_message_database": true,
            "use_secret_chats": false,
            "system_language_code": "ru",
            "device_model": deviceModel,
            "system_version": systemVersion,
            "application_version": appVersion,
            "enable_storage_optimizer": true,
            "ignore_file_names": false
        ])
    }

    // MARK: - Ответы на запросы

    private func handleResult(_ extra: String, _ result: [String: Any]) {
        if extra == "loadChats" || extra.hasPrefix("loadChats:") {
            handleChatListLoadResult(extra: extra, result: result)
            return
        }
        if extra == "chats" || extra.hasPrefix("chats:") {
            handleChatListResult(extra: extra, result: result)
            return
        }
        if result.string("@type") == "error" {
            if extra == "sessions" { sessionsLoaded = true }
            if extra.hasPrefix("storage:") {
                let key = String(extra.dropFirst("storage:".count))
                if let continuation = storageContinuations.removeValue(forKey: key) { continuation.resume(returning: "") }
                return
            }
            if extra.hasPrefix("profile:") || extra.hasPrefix("profileFull:") {
                viewedProfileLoading = false
                viewedProfileError = result.string("message").isEmpty ? "Не удалось загрузить профиль" : result.string("message")
                return
            }
            let message = result.string("message")
            if stage == .ready {
                notice = message.isEmpty ? "Ошибка запроса" : message
                scheduleNoticeClear()
            } else {
                errorText = message
            }
            if extra.hasPrefix("history:") {
                let parts = extra.split(separator: ":")
                if parts.count > 1, let id = Int64(parts[1]), historyRequests[id] == extra {
                    historyRequests.removeValue(forKey: id)
                    if currentChat?.id == id { loadingHistory = false }
                }
            }
            if extra.hasPrefix("send:") {
                isSending = false
                if let pending = pendingTexts.removeValue(forKey: extra) {
                    textSendFailure = TextSendReceipt(id: UUID(), chatId: pending.chatId, text: pending.text)
                }
            }
            if extra.hasPrefix("user:"), let id = Int64(extra.dropFirst(5)) { requestedUsers.remove(id) }
            return
        }

        if extra == "library:version" {
            libraryVersion = result.string("value")
            return
        }
        if extra == "contacts" {
            contactIds = Set(result.int64Array("user_ids"))
            contacts = contactIds.compactMap { userCache[$0] }.sorted { $0.displayName < $1.displayName }
            contactsLoaded = true
            contactIds.forEach { ensureUser($0) }
            return
        }
        if extra == "contactChat" {
            upsertChat(result)
            selectedContactChat = chatStore[result.int64("id")]
            return
        }
        if extra == "sessions" {
            sessions = result.array("sessions").map(TelegramSession.init)
            sessionsLoaded = true
            return
        }
        if extra == "terminateSession" { loadSessions(); return }

        if extra.hasPrefix("profile:") {
            let id = Int64(extra.dropFirst("profile:".count)) ?? 0
            guard id == viewedProfileId else { return }
            var user = UserProfile.from(result)
            if let existing = viewedProfile {
                user.photoPath = existing.photoPath ?? user.photoPath
                user.bio = existing.bio
                user.isBlocked = existing.isBlocked
                user.canBeCalled = existing.canBeCalled
                user.supportsVideoCalls = existing.supportsVideoCalls
                user.commonChatCount = existing.commonChatCount
                user.personalChatId = existing.personalChatId
            }
            viewedProfile = user
            viewedProfileLoading = false
            userCache[user.id] = user
            if let fileId = user.photoFileId, user.photoPath == nil {
                userPhotoOwners[fileId] = user.id
                downloadFile(fileId, chatId: 0)
            }
            return
        }

        if extra.hasPrefix("profileFull:") {
            let id = Int64(extra.dropFirst("profileFull:".count)) ?? 0
            guard id == viewedProfileId else { return }
            var user = viewedProfile ?? userCache[id] ?? UserProfile()
            if user.id == 0 { user.id = id }
            user.applyFullInfo(result)
            viewedProfile = user
            viewedProfileLoading = false
            userCache[id] = user
            return
        }

        if extra == "contactsAdd" {
            loadContacts()
            return
        }

        if extra == "blockUser" || extra.hasPrefix("blockUser:") { loadBlockedUsers(); return }

        if extra.hasPrefix("reportChat:") {
            let type = result.string("@type")
            if type == "reportChatResultOk" {
                reportComplete = true
                reportOptions = []
                reportTitle = ""
                reportNeedsMessages = false
                reportNeedsText = false
            } else if type == "reportChatResultOptionRequired" {
                reportTitle = result.string("title")
                reportOptions = result.array("options").compactMap { option in
                    let id = option.string("id")
                    let text = option.string("text")
                    guard !id.isEmpty else { return nil }
                    return TelegramReportOption(id: id, text: text)
                }
                reportNeedsMessages = false
                reportNeedsText = false
            } else if type == "reportChatResultTextRequired" {
                reportOptionId = result.string("option_id")
                reportTextOptional = result.bool("is_optional")
                reportNeedsText = true
                reportNeedsMessages = false
            } else if type == "reportChatResultMessagesRequired" {
                reportNeedsMessages = true
                reportNeedsText = false
            }
            return
        }

        if extra == "reportChatPhoto" { return }

        if extra == "blockedUsers" {
            var loaded: [UserProfile] = []
            for sender in result.array("senders") where sender.string("@type") == "messageSenderUser" {
                let id = sender.int64("user_id")
                guard id > 0 else { continue }
                ensureUser(id)
                if let user = userCache[id] { loaded.append(user); continue }
                var placeholder = UserProfile()
                placeholder.id = id
                loaded.append(placeholder)
            }
            blockedUsers = loaded.sorted { $0.displayName < $1.displayName }
            return
        }

        if extra == "profileSetName" || extra == "profileSetUsername" || extra == "profileSetBio" {
            refreshOwnProfile()
            if viewedProfileId == myId { openUserProfile(myId) }
            return
        }

        if extra.hasPrefix("privacy:") {
            let key = String(extra.dropFirst("privacy:".count))
            let rules = result.array("rules")
            let types = Set(rules.map { $0.string("@type") })
            if types.contains("userPrivacySettingRuleAllowAll") { privacyLevels[key] = .everyone }
            else if types.contains("userPrivacySettingRuleAllowContacts") { privacyLevels[key] = .contacts }
            else if types.contains("userPrivacySettingRuleRestrictAll") { privacyLevels[key] = .nobody }
            else { privacyLevels[key] = .custom }
            return
        }

        if extra.hasPrefix("privacySet:") { loadPrivacySettings(); return }

        if extra.hasPrefix("storage:") {
            let key = String(extra.dropFirst("storage:".count))
            let size = result.int64("size")
            let count = result.int("count")
            let formatter = ByteCountFormatter()
            formatter.countStyle = .file
            let value = formatter.string(fromByteCount: size) + " · \(count) files"
            if let continuation = storageContinuations.removeValue(forKey: key) { continuation.resume(returning: value) }
            return
        }

        if extra == "myStars" {
            let amount = result.dict("star_amount") ?? [:]
            starCount = amount.int64("star_count")
            starsLoaded = true
            return
        }

        if extra == "customEmoji" {
            for sticker in result.array("stickers") {
                let fullType = sticker.dict("full_type") ?? [:]
                guard fullType.string("@type") == "stickerFullTypeCustomEmoji" else { continue }
                let customEmojiId = fullType.int64("custom_emoji_id")
                let fileId = (sticker.dict("sticker") ?? [:]).int("id")
                guard customEmojiId > 0, fileId > 0 else { continue }
                customEmojiFileOwners[fileId] = customEmojiId
                downloadFile(fileId, chatId: 0)
            }
            return
        }

        if extra.hasPrefix("file:") {
            handleFile(["file": result])
            return
        }

        if extra == "me" {
            profile = UserProfile.from(result)
            myId = profile.id
            if let fileId = profile.photoFileId {
                userPhotoOwners[fileId] = profile.id
                downloadFile(fileId, chatId: 0)
            }
            return
        }

        if extra.hasPrefix("searchChat:") {
            guard extra.hasPrefix("searchChat:\(searchGeneration):") else { return }
            upsertChat(result)
            requestChatPhoto(result)
            if let chat = chatStore[result.int64("id")], !searchResults.contains(where: { $0.id == chat.id }) {
                searchResults.append(chat)
            }
            return
        }

        if extra.hasPrefix("chat:") {
            upsertChat(result)
            requestChatPhoto(result)
            let id = result.int64("id")
            if pendingSearchIds.remove(id) != nil, let chat = chatStore[id] {
                searchResults.append(chat)
                searchResults.sort { $0.order > $1.order }
            }
            return
        }

        if extra.hasPrefix("user:") {
            let user = UserProfile.from(result)
            userCache[user.id] = user
            requestedUsers.remove(user.id)
            applyUserName(user)
            return
        }

        // Chat list results are handled before generic errors.

        if extra.hasPrefix("history:") {
            handleHistory(extra: extra, result: result)
            return
        }

        if extra.hasPrefix("editMessage:") {
            let parts = extra.split(separator: ":")
            let chatId = parts.count > 1 ? Int64(parts[1]) ?? result.int64("chat_id") : result.int64("chat_id")
            let messageId = parts.count > 2 ? Int64(parts[2]) ?? result.int64("id") : result.int64("id")
            if let item = MessageItem.from(result, chatId: chatId) { insertMessage(item, replacing: messageId) }
            return
        }

        if extra.hasPrefix("send:") {
            isSending = false
            let chatId = extra.split(separator: ":").dropFirst().first.flatMap { Int64($0) } ?? result.int64("chat_id")
            guard let item = MessageItem.from(result, chatId: chatId) else { return }
            if let pending = pendingTexts.removeValue(forKey: extra) {
                let receipt = TextSendReceipt(id: UUID(), chatId: pending.chatId, text: pending.text)
                textSendReceipt = receipt
                pendingTextByMessageId[item.id] = receipt
            }
            insertMessage(item)
            bumpChat(with: item)
            registerMedia(for: item, chatId: chatId, autoDownload: true)
            return
        }

        if extra.hasPrefix("searchChatMessages:") {
            inChatSearchResults = result.array("messages").compactMap { json in
                guard var item = MessageItem.from(json) else { return nil }
                item.senderName = name(for: item.senderId)
                return item
            }
            return
        }

        if extra.hasPrefix("searchMessages:") {
            messageSearchResults = result.array("messages").compactMap { json in
                guard var item = MessageItem.from(json) else { return nil }
                item.senderName = name(for: item.senderId)
                return item
            }
            return
        }

        if extra.hasPrefix("search:") {
            guard extra == "search:\(searchGeneration)" else { return }
            let ids = result.int64Array("chat_ids")
            for id in ids {
                if let chat = chatStore[id] {
                    if !searchResults.contains(where: { $0.id == id }) {
                        searchResults.append(chat)
                    }
                } else {
                    pendingSearchIds.insert(id)
                    engine.send([
                        "@type": "getChat",
                        "chat_id": id,
                        "@extra": "searchChat:\(searchGeneration):\(id)"
                    ])
                }
            }
            searchResults.sort { $0.order > $1.order }
        }
    }

    private func handleChatListLoadResult(extra: String, result: [String: Any]) {
        let parts = extra.split(separator: ":")
        let generation = parts.count > 1 ? Int(parts[1]) ?? -1 : chatListGeneration
        let page = parts.count > 2 ? Int(parts[2]) ?? 0 : 0
        guard generation == chatListGeneration else { return }
        recordChatListDiagnostic("loadChats result type=\(result.string("@type")) page=\(page) code=\(result.int("code"))")

        if result.string("@type") == "error" {
            if result.int("code") == 404 {
                fetchLoadedChats(generation: generation)
                return
            }
            chatsLoading = false
            chatsLoaded = true
            chatListError = chatListFailureMessage(result)
            recordChatListDiagnostic("loadChats error \(result.int("code")) \(result.string("message"))")
            // Expose anything already cached instead of hiding it behind a remote-load error.
            fetchLoadedChats(generation: generation)
            return
        }

        // loadChats may return partial pages. Only error 404 proves the list end;
        // cap pathological servers without silently claiming a complete list.
        if page < 49 {
            requestChatListPage(generation: generation, page: page + 1)
        } else {
            chatListError = "Не удалось полностью загрузить чаты. Повторите попытку."
            chatsLoading = false
            chatsLoaded = true
            // Still expose chats that were already loaded; the explicit error is not hidden.
            fetchLoadedChats(generation: generation)
        }
    }

    private func handleChatListResult(extra: String, result: [String: Any]) {
        let parts = extra.split(separator: ":")
        let generation = parts.count > 1 ? Int(parts[1]) ?? -1 : chatListGeneration
        guard generation == chatListGeneration else { return }

        if result.string("@type") == "error" {
            chatsLoading = false
            chatsLoaded = true
            chatListError = chatListFailureMessage(result)
            recordChatListDiagnostic("getChats error \(result.int("code")) \(result.string("message"))")
            return
        }

        chatsLoaded = true
        chatsLoading = false
        let ids = result.int64Array("chat_ids")
        recordChatListDiagnostic("getChats ids=\(ids.count) known=\(chatStore.count) visibleBefore=\(chats.count)")
        for id in ids where id != 0 && (chatStore[id]?.order ?? 0) == 0 {
            engine.send([
                "@type": "getChat",
                "chat_id": id,
                "@extra": "chat:\(id)"
            ])
        }
        publishChats()
    }

    private func chatListFailureMessage(_ result: [String: Any]) -> String {
        let message = result.string("message").trimmingCharacters(in: .whitespacesAndNewlines)
        if !message.isEmpty { return message }
        let code = result.int("code")
        return code == 0 ? "Не удалось загрузить чаты. Повторите попытку." : "Ошибка загрузки чатов (код \(code))."
    }

    // MARK: - История

    private func handleHistory(extra: String, result: [String: Any]) {
        let parts = extra.split(separator: ":")
        let chatId = Int64(parts.count > 1 ? String(parts[1]) : "0") ?? 0
        let fromId = Int64(parts.count > 2 ? String(parts[2]) : "0") ?? 0
        guard chatId != 0, historyRequests[chatId] == extra else { return }
        historyRequests.removeValue(forKey: chatId)

        let incoming = result.array("messages").compactMap { json -> MessageItem? in
            var item = MessageItem.from(json, chatId: chatId)
            let senderId = item?.senderId
            item?.senderName = name(for: senderId)
            return item
        }

        var store = historyStore[chatId] ?? []
        for item in incoming {
            if let existingIndex = store.firstIndex(where: { $0.id == item.id }) {
                var merged = item
                merged.photoPath = merged.photoPath ?? store[existingIndex].photoPath
                merged.isDeleted = store[existingIndex].isDeleted
                merged.replyPreview = store[existingIndex].replyPreview ?? merged.replyPreview
                merged.replySender = store[existingIndex].replySender ?? merged.replySender
                store[existingIndex] = merged
            } else {
                store.append(item)
            }
        }

        // Удалённые сообщения из локального архива.
        if ghost.effectiveKeepDeleted {
            for tombstone in DeletedStore.shared.tombstones(for: chatId) where !store.contains(where: { $0.id == tombstone.id }) {
                store.append(tombstone)
            }
        }
        store.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }

        // Подтягиваем превью ответов из уже загруженной истории.
        for index in store.indices {
            guard let targetId = store[index].replyToId,
                  store[index].replyPreview == nil,
                  let target = store.first(where: { $0.id == targetId }) else { continue }
            store[index].replyPreview = preview(target)
            store[index].replySender = target.isOutgoing ? "Вы" : (target.senderName ?? (chatStore[chatId]?.kind == .private ? chatStore[chatId]?.title : nil))
        }

        historyStore[chatId] = store
        if currentChat?.id == chatId {
            loadingHistory = false
            hasMoreHistory = !incoming.isEmpty
        }

        if currentChat?.id == chatId {
            publishMessages(chatId: chatId)
            markRead(chatId: chatId)
        }

        for item in incoming {
            registerMedia(for: item, chatId: chatId, autoDownload: ghost.autoDownloadMedia)
            ensureUser(item.senderId)
        }

        if var chat = chatStore[chatId], chat.lastText.isEmpty, let last = store.last(where: { !$0.isDeleted }) {
            chat.lastText = preview(last)
            chat.lastDate = last.date
            chatStore[chatId] = chat
            publishChats()
        } else if var chat = chatStore[chatId], chat.lastText.isEmpty, let last = store.last {
            chat.lastText = "Сообщение удалено"
            chat.lastDate = last.date
            chatStore[chatId] = chat
            publishChats()
        }
    }

    private func sendTypingReadIfNeeded(chatId: Int64) {
        guard currentChat?.id == chatId else { return }
        guard !ghost.effectiveReadReceiptsOff else {
            if var summary = chatStore[chatId] {
                summary.unreadCount = 0
                chatStore[chatId] = summary
                publishChats()
            }
            return
        }
        markRead(chatId: chatId)
    }

    // MARK: - Удалённые сообщения

    private func handleDeleted(_ update: [String: Any]) {
        let chatId = update.int64("chat_id")
        let ids = Set(update.int64Array("message_ids"))
        guard !ids.isEmpty else { return }

        let removed = (historyStore[chatId] ?? []).filter { ids.contains($0.id) }
        if ghost.effectiveKeepDeleted, chatStore[chatId]?.kind != .secret {
            for item in removed where item.canSave && !item.isDeleted {
                _ = DeletedStore.shared.remember(item)
            }
            deletedCount = DeletedStore.shared.totalCount
        }

        historyStore[chatId]?.removeAll { ids.contains($0.id) }
        if currentChat?.id == chatId { publishMessages(chatId: chatId) }
        refreshSummaryPreview(chatId: chatId)
    }

    // MARK: - Файлы

    private func handleFile(_ update: [String: Any]) {
        guard let file = update.dict("file") else { return }
        let fileId = file.int("id")
        let local = file.dict("local") ?? [:]
        guard local.bool("is_downloading_completed") else { return }
        let path = local.string("path")
        guard !path.isEmpty else { return }

        if let owner = fileOwners[fileId] {
            mutateMessage(chatId: owner.chatId, messageId: owner.messageId) { item in
                if item.photoFileId == fileId {
                    item.photoPath = path
                    if item.kind == .photo { item.mediaPath = path }
                }
                if item.mediaFileId == fileId {
                    item.mediaPath = path
                    if item.kind == .photo { item.photoPath = path }
                }
                if item.thumbnailFileId == fileId { item.thumbnailPath = path }
            }
        }
        if let chatId = chatPhotoOwners[fileId] {
            mutateChat(chatId) { $0.photoPath = path }
        }
        if let customEmojiId = customEmojiFileOwners[fileId] {
            customEmojiPaths[customEmojiId] = path
        }
        if let userId = userPhotoOwners[fileId] {
            if var user = userCache[userId] {
                user.photoPath = path
                userCache[userId] = user
                if userId == myId { profile.photoPath = path }
                if viewedProfileId == userId { viewedProfile?.photoPath = path }
            } else if userId == myId {
                profile.photoPath = path
            } else if viewedProfileId == userId {
                viewedProfile?.photoPath = path
            }
        }
    }

    private func downloadFile(_ fileId: Int, chatId: Int64) {
        engine.send([
            "@type": "downloadFile",
            "file_id": fileId,
            "priority": 16,
            "offset": 0,
            "limit": 0,
            "synchronous": false,
            "@extra": "file:\(fileId)"
        ])
    }

    private func requestChatPhoto(_ json: [String: Any]) {
        let fileId = ((json.dict("photo") ?? [:]).dict("small") ?? [:]).int("id")
        if fileId > 0 {
            chatPhotoOwners[fileId] = json.int64("id")
            downloadFile(fileId, chatId: json.int64("id"))
        }
    }

    // MARK: - Печатает…

    private func handleChatAction(_ update: [String: Any]) {
        let chatId = update.int64("chat_id")
        guard chatId == currentChat?.id else { return }
        let sender = update.dict("sender_id") ?? [:]
        let senderId = sender.string("@type") == "messageSenderUser" ? sender.int64("user_id") : 0
        let action = update.dict("action") ?? [:]
        let isTyping = action.string("@type") == "chatActionTyping"

        if isTyping, senderId != myId {
            typingText = "\(name(for: senderId) ?? "Собеседник") печатает…"
            typingTask?.cancel()
            typingTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled, let self else { return }
                self.typingText = nil
            }
        } else if !isTyping, senderId != myId {
            typingText = nil
        }
    }

    // MARK: - Стор

    private func upsertChat(_ json: [String: Any]) {
        let id = json.int64("id")
        guard id != 0 else { return }

        let type = json.dict("type") ?? [:]
        let kind: ChatKind
        switch type.string("@type") {
        case "chatTypePrivate": kind = .private
        case "chatTypeBasicGroup": kind = .group
        case "chatTypeSupergroup": kind = type.bool("is_channel") ? .channel : .group
        case "chatTypeSecret": kind = .secret
        default: kind = .other
        }

        var summary = chatStore[id] ?? ChatSummary(
            id: id,
            title: json.string("title"),
            kind: kind,
            unreadCount: 0,
            lastText: "",
            lastDate: nil,
            order: 0,
            photoFileId: nil,
            photoPath: nil,
            isMuted: false,
            isPinned: false,
            lastSenderName: nil
        )
        if !json.string("title").isEmpty { summary.title = json.string("title") }
        readOutbox[id] = json.int64("last_read_outbox_message_id")
        summary.kind = kind
        summary.unreadCount = json.int("unread_count")
        let notificationSettings = json.dict("notification_settings") ?? [:]
        notificationSettingsStore[id] = notificationSettings
        summary.isMuted = !notificationSettings.bool("use_default_mute_for") && notificationSettings.int("mute_for") > 0

        if let last = json.dict("last_message"), let item = MessageItem.from(last, chatId: id) {
            summary.lastText = preview(item)
            summary.lastDate = item.date
            if kind == .group || kind == .channel, !item.isOutgoing {
                summary.lastSenderName = name(for: item.senderId)
            }
        }
        let photoFileId = ((json.dict("photo") ?? [:]).dict("small") ?? [:]).int("id")
        if photoFileId > 0 { summary.photoFileId = photoFileId }

        applyPositions(json.array("positions"), to: &summary)
        chatStore[id] = summary
        publishChats()

        if let last = json.dict("last_message"), let item = MessageItem.from(last, chatId: id) {
            ensureUser(item.senderId)
        }
    }

    private func applyPositions(_ positions: [[String: Any]], to summary: inout ChatSummary) {
        // Snapshots without a main-list entry must not erase a newer updateChatPosition.
        // An explicitly present order == 0 entry removes the chat from the list.
        guard let main = ChatListLogic.mainPosition(in: positions) else { return }
        summary.order = main.order
        summary.isPinned = main.isPinned
    }

    private func mutateChat(_ chatId: Int64, _ change: (inout ChatSummary) -> Void) {
        guard var summary = chatStore[chatId] else { return }
        change(&summary)
        chatStore[chatId] = summary
        if currentChat?.id == chatId {
            currentChat = summary
        }
        publishChats()
    }

    private func publishChats() {
        var values = Array(chatStore.values)
        if ghost.effectiveReadReceiptsOff {
            for index in values.indices where locallyReadChats.contains(values[index].id) {
                values[index].unreadCount = 0
            }
        }
        chats = ChatListLogic.sortedVisible(values)
        if chatStore.count > 0 || !chats.isEmpty { recordChatListDiagnostic("publishChats known=\(chatStore.count) visible=\(chats.count)") }
        if let current = currentChat, let fresh = chatStore[current.id] {
            currentChat = fresh
        }
    }

    private func bumpChat(with item: MessageItem) {
        guard var summary = chatStore[item.chatId] else { return }
        summary.lastText = preview(item)
        summary.lastDate = item.date
        if summary.kind == .group || summary.kind == .channel, !item.isOutgoing {
            summary.lastSenderName = item.senderName ?? name(for: item.senderId)
        } else {
            summary.lastSenderName = nil
        }
        // TDLib updateChatReadInbox is authoritative for unread counters.
        chatStore[item.chatId] = summary
        publishChats()
    }

    private func refreshSummaryPreview(chatId: Int64) {
        guard var summary = chatStore[chatId] else { return }
        let store = historyStore[chatId] ?? []
        if let last = store.last(where: { !$0.isDeleted }) {
            summary.lastText = preview(last)
            summary.lastDate = last.date
            summary.lastSenderName = last.isOutgoing ? nil : last.senderName
        } else if let last = store.last {
            summary.lastText = "Сообщение удалено"
            summary.lastDate = last.date
        }
        chatStore[chatId] = summary
        publishChats()
    }

    private func insertMessage(_ item: MessageItem, replacing oldId: Int64? = nil) {
        var store = historyStore[item.chatId] ?? []
        let existing = store.first { $0.id == item.id || $0.id == oldId }
        var inserted = item
        if let existing {
            inserted.photoPath = item.photoPath ?? existing.photoPath
            inserted.mediaPath = item.mediaPath ?? existing.mediaPath
            inserted.thumbnailPath = item.thumbnailPath ?? existing.thumbnailPath
            inserted.replyPreview = item.replyPreview ?? existing.replyPreview
            inserted.replySender = item.replySender ?? existing.replySender
        }
        store.removeAll { $0.id == item.id || ($0.id == oldId) }
        store.append(inserted)
        store.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        historyStore[item.chatId] = store
        if currentChat?.id == item.chatId {
            publishMessages(chatId: item.chatId)
            sendTypingReadIfNeeded(chatId: item.chatId)
        }
    }

    private func replaceMessage(_ json: [String: Any], chatId: Int64, messageId: Int64) {
        guard var item = MessageItem.from(json, chatId: chatId) else { return }
        item.senderName = name(for: item.senderId)
        if var store = historyStore[chatId], let index = store.firstIndex(where: { $0.id == messageId }) {
            let existing = store[index]
            item.isDeleted = existing.isDeleted
            item.photoPath = existing.photoPath ?? item.photoPath
            item.mediaPath = existing.mediaPath ?? item.mediaPath
            item.thumbnailPath = existing.thumbnailPath ?? item.thumbnailPath
            item.senderId = item.senderId ?? existing.senderId
            item.senderName = item.senderName ?? existing.senderName
            item.canSave = existing.canSave
            item.isPending = existing.isPending
            item.sendFailed = existing.sendFailed
            item.isUnread = existing.isUnread
            item.isEdited = existing.isEdited || item.isEdited
            item.isPinned = existing.isPinned
            item.reactions = existing.reactions
            if item.replyToId == nil {
                item.replyToId = store[index].replyToId
                item.replyPreview = store[index].replyPreview
                item.replySender = store[index].replySender
            }
            store[index] = item
            historyStore[chatId] = store
            if currentChat?.id == chatId { publishMessages(chatId: chatId) }
            registerMedia(for: item, chatId: chatId, autoDownload: ghost.autoDownloadMedia)
        }
    }

    private func mutateMessage(chatId: Int64, messageId: Int64, _ change: (inout MessageItem) -> Void) {
        guard var store = historyStore[chatId], let index = store.firstIndex(where: { $0.id == messageId }) else { return }
        change(&store[index])
        historyStore[chatId] = store
        if currentChat?.id == chatId { publishMessages(chatId: chatId) }
    }

    private func messageDocument(chatId: Int64, messageId: Int64, content: [String: Any]) -> [String: Any]? {
        guard let existing = historyStore[chatId]?.first(where: { $0.id == messageId }) else {
            return nil
        }
        return [
            "id": messageId,
            "chat_id": chatId,
            "date": Int(existing.date.timeIntervalSince1970),
            "is_outgoing": existing.isOutgoing,
            "sender_id": ["@type": "messageSenderUser", "user_id": existing.senderId ?? 0],
            "edit_date": existing.isEdited ? 1 : 0,
            "content": content
        ]
    }

    private func publishMessages(chatId: Int64) {
        var store = historyStore[chatId] ?? []
        if !ghost.effectiveKeepDeleted {
            store.removeAll { $0.isDeleted }
        } else {
            for tombstone in DeletedStore.shared.tombstones(for: chatId) where !store.contains(where: { $0.id == tombstone.id }) {
                store.append(tombstone)
            }
        }
        store.sort { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
        for index in store.indices where store[index].isOutgoing {
            store[index].isUnread = store[index].id > (readOutbox[chatId] ?? 0)
        }
        messages = store
    }

    // MARK: - Прочитано

    private func markRead(chatId: Int64) {
        guard applicationActive, currentChat?.id == chatId else { return }
        locallyReadChats.insert(chatId)
        saveLocalRead()
        if var updated = chatStore[chatId] {
            updated.unreadCount = 0
            chatStore[chatId] = updated
            publishChats()
        }

        guard !ghost.effectiveReadReceiptsOff else { return }
        let ids = (historyStore[chatId] ?? [])
            .filter { !$0.isDeleted }
            .suffix(60)
            .map(\.id)
        guard !ids.isEmpty else { return }
        engine.send([
            "@type": "viewMessages",
            "chat_id": chatId,
            "message_ids": ids,
            "source": ["@type": "messageSourceChatHistory"],
            "force_read": true
        ])
    }

    private func loadLocalRead() {
        let values = UserDefaults.standard.array(forKey: Key.localRead) as? [NSNumber] ?? []
        locallyReadChats = Set(values.map(\.int64Value))
    }

    private func saveLocalRead() {
        let values = locallyReadChats.map { NSNumber(value: $0) }
        UserDefaults.standard.set(values, forKey: Key.localRead)
    }

    // MARK: - Пользователи

    private func ensureUser(_ id: Int64?) {
        guard let id, id > 0, userCache[id] == nil, !requestedUsers.contains(id) else { return }
        requestedUsers.insert(id)
        engine.send([
            "@type": "getUser",
            "user_id": id,
            "@extra": "user:\(id)"
        ])
    }

    private func name(for id: Int64?) -> String? {
        guard let id else { return nil }
        if id == myId { return "Вы" }
        if let user = userCache[id] {
            return user.displayName
        }
        if let chat = chatStore[id] {
            return chat.title
        }
        return nil
    }

    private func applyUserName(_ user: UserProfile) {
        if contactIds.contains(user.id) {
            contacts.removeAll { $0.id == user.id }
            contacts.append(user)
            contacts.sort { $0.displayName < $1.displayName }
        }
        for chatId in historyStore.keys {
            guard var store = historyStore[chatId] else { continue }
            var changed = false
            for index in store.indices where store[index].senderId == user.id {
                store[index].senderName = user.displayName
                changed = true
            }
            if changed {
                historyStore[chatId] = store
                if currentChat?.id == chatId { publishMessages(chatId: chatId) }
            }
        }
        for chatId in chatStore.keys {
            guard let last = historyStore[chatId]?.last(where: { !$0.isDeleted }),
                  last.senderId == user.id,
                  var summary = chatStore[chatId] else { continue }
            summary.lastSenderName = user.displayName
            chatStore[chatId] = summary
        }
        publishChats()
    }

    // MARK: - Утилиты

    private func preview(_ item: MessageItem) -> String {
        if item.isDeleted { return "Сообщение удалено" }
        switch item.kind {
        case .text: return item.text
        case .photo: return item.text.isEmpty ? "📷 Фото" : "📷 \(item.text)"
        case .video: return item.text.isEmpty ? "🎬 Видео" : "🎬 \(item.text)"
        case .videoNote: return "🎬 Видеосообщение"
        case .voice: return "🎤 Голосовое"
        case .audio: return item.text.isEmpty ? "🎵 Аудио" : "🎵 \(item.text)"
        case .sticker: return item.text
        case .document: return "📎 \(item.text)"
        case .animation: return "GIF"
        case .poll: return "📊 \(item.text)"
        case .location: return "📍 Геопозиция"
        case .call: return "📞 Звонок"
        case .other: return item.text.isEmpty ? "Сообщение" : item.text
        }
    }

    private func scheduleNoticeClear() {
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled, let self else { return }
            self.notice = nil
        }
    }

    // MARK: - Поиск по чатам (для UI)

    func filteredChats(folder: ChatFolder) -> [ChatSummary] {
        switch folder {
        case .all: return chats
        case .unread: return chats.filter { $0.unreadCount > 0 }
        case .personal: return chats.filter { $0.kind == .private || $0.kind == .saved }
        case .groups: return chats.filter { $0.kind == .group || $0.kind == .secret }
        case .channels: return chats.filter { $0.kind == .channel }
        }
    }

    func chat(withId id: Int64) -> ChatSummary? {
        chatStore[id]
    }

    var recentCalls: [MessageItem] {
        historyStore.values
            .flatMap { $0 }
            .filter { $0.kind == .call }
            .sorted { $0.date > $1.date }
    }
}

enum ChatFolder: String, CaseIterable, Identifiable {
    case all = "Все"
    case unread = "Непрочитанные"
    case personal = "Личные"
    case groups = "Группы"
    case channels = "Каналы"

    var id: String { rawValue }
}


