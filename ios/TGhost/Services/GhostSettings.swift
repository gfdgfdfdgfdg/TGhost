import Foundation

/// Настройки Ghost-режима. Каждая функция управляется отдельно.
/// Хранятся в UserDefaults, применяются к запросам TDLib в AppModel.
final class GhostSettings: ObservableObject {
    static let shared = GhostSettings()

    private enum Key {
        static let master = "ghost.master"
        static let receipts = "ghost.receipts"
        static let online = "ghost.online"
        static let typing = "ghost.typing"
        static let keepDeleted = "ghost.keepDeleted"
        static let autoMedia = "ghost.autoMedia"
        static let ghostChatsOnly = "ghost.chatsOnly"
    }

    /// Главный выключатель. Если выключен — ни одна ghost-функция не действует.
    @Published var masterEnabled: Bool { didSet { save(masterEnabled, Key.master) } }

    /// Читать, не отправляя отправителю отметку «прочитано».
    @Published var hideReadReceipts: Bool { didSet { save(hideReadReceipts, Key.receipts) } }

    /// Не показывать «в сети», статус «был(а) недавно».
    @Published var hideOnline: Bool { didSet { save(hideOnline, Key.online) } }

    /// Не отправлять собеседнику «печатает…».
    @Published var hideTyping: Bool { didSet { save(hideTyping, Key.typing) } }

    /// Сохранять удалённые сообщения локально и показывать их с пометкой.
    @Published var keepDeleted: Bool { didSet { save(keepDeleted, Key.keepDeleted) } }

    /// Автоматически скачивать фото в чатах.
    @Published var autoDownloadMedia: Bool { didSet { save(autoDownloadMedia, Key.autoMedia) } }

    /// Ghost-режим только для выбранных чатов (пока — глобальный флаг,
    /// список исключений появится в следующей итерации).
    @Published var ghostChatsOnly: Bool { didSet { save(ghostChatsOnly, Key.ghostChatsOnly) } }

    private init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            Key.master: false,
            Key.receipts: false,
            Key.online: false,
            Key.typing: false,
            Key.keepDeleted: false,
            Key.autoMedia: true,
            Key.ghostChatsOnly: false
        ])
        masterEnabled = defaults.bool(forKey: Key.master)
        hideReadReceipts = defaults.bool(forKey: Key.receipts)
        hideOnline = defaults.bool(forKey: Key.online)
        hideTyping = defaults.bool(forKey: Key.typing)
        keepDeleted = defaults.bool(forKey: Key.keepDeleted)
        autoDownloadMedia = defaults.bool(forKey: Key.autoMedia)
        ghostChatsOnly = defaults.bool(forKey: Key.ghostChatsOnly)
    }

    // MARK: - Действующие значения

    var effectiveReadReceiptsOff: Bool { masterEnabled && hideReadReceipts }
    var effectiveHideOnline: Bool { masterEnabled && hideOnline }
    var effectiveHideTyping: Bool { masterEnabled && hideTyping }
    /// Only voluntary retention of content already delivered to this device; protected/self-destruct content is excluded.
    var effectiveKeepDeleted: Bool { masterEnabled && keepDeleted }

    var activeFeatureCount: Int {
        [hideReadReceipts, hideOnline, hideTyping, keepDeleted].filter { $0 }.count + (autoDownloadMedia ? 0 : 0)
    }

    private func save(_ value: Bool, _ key: String) {
        UserDefaults.standard.set(value, forKey: key)
        objectWillChange.send()
    }
}
