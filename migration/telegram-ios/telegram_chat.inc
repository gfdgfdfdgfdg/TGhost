
import GGCore

extension ChatControllerImpl {
    var phantomAvailable: Bool {
        guard let id = self.chatLocation.peerId, id.namespace != Namespaces.Peer.SecretChat,
              !(id.namespace == Namespaces.Peer.CloudUser && id.id._internalGetInt64Value() == 777000),
              !self.presentationInterfaceState.isNotAccessible,
              case .standard(.default) = self.presentationInterfaceState.mode else { return false }
        if let subject = self.presentationInterfaceState.subject {
            if case .message = subject { return true }
            return false
        }
        return true
    }
    var phantomAllowed: Bool {
        phantomAvailable && !self.presentationInterfaceState.copyProtectionEnabled && !self.presentationInterfaceState.myCopyProtectionEnabled
    }
    func phantomConnect() {
        guard phantomAvailable, let id = chatLocation.peerId else {
            phantomLocal?.detach()
            phantomLocal = nil
            phantomScope = ""
            return
        }
        let scope = "\(context.account.id):\(context.account.peerId.toInt64()):\(id.toInt64()):\(chatLocation.threadId ?? 0)"
        if phantomScope != scope {
            phantomLocal?.detach()
            phantomScope = scope
            phantomLocal = PhantomSession(scope: scope)
        }
        phantomLocal?.onMask = { [weak self] mask in
            guard let self else { return }
            if mask {
                if self.phantomTitle == nil, let original = self.chatTitleView {
                    let alias = UILabel()
                    alias.text = "Чат · " + PhantomCipher.digest(scope).prefix(4).uppercased()
                    alias.textColor = .label
                    alias.font = .preferredFont(forTextStyle: .headline)
                    alias.textAlignment = .center
                    alias.sizeToFit()
                    self.phantomTitle = alias
                    if self.navigationItem.titleView === original { self.navigationItem.titleView = alias }
                }
                self.avatarNode?.view.isHidden = true
            } else if let title = self.phantomTitle {
                if self.navigationItem.titleView === title { self.navigationItem.titleView = self.chatTitleView }
                self.phantomTitle = nil
                self.avatarNode?.view.isHidden = false
            }
        }
        phantomLocal?.attach(self.view, host: self.view)
    }
    func phantomLeave() {
        if let local = phantomLocal, local.store.flag("position"), phantomAllowed, self.isNodeLoaded {
            var first: Int32?
            chatDisplayNode.historyNode.forEachVisibleMessageItemNode { item in
                if let id = item.item?.message.id, id.namespace == Namespaces.Message.Cloud, id.peerId == self.chatLocation.peerId {
                    first = min(first ?? id.id,id.id)
                }
            }
            if let first { local.store.set("anchor", Int(first)) }
        }
        phantomLocal?.detach()
    }
    func phantomDraft() {
        guard let local = phantomLocal else { return }
        guard phantomAllowed else {
            local.stop()
            local.track("")
            local.panel?.dismiss(animated: false)
            local.panel = nil
            return
        }
        let state = presentationInterfaceState.interfaceState
        if state.editMessage == nil && state.postSuggestionState == nil {
            local.track(state.composeInputState.inputText.string)
        } else { local.track("") }
    }
    private func phantomGo(_ id: Int32) {
        guard phantomAllowed, let peerId = chatLocation.peerId else { return }
        let target = MessageId(peerId: peerId, namespace: Namespaces.Message.Cloud, id: id)
        self.navigateToMessage(messageLocation: .id(target, NavigateToMessageParams(timestamp: nil, quote: nil)), animated: true)
    }
    private func phantomEntry(_ m: Message) -> PhantomEntry? {
        guard phantomAllowed, m.id.peerId == chatLocation.peerId, m.id.namespace == Namespaces.Message.Cloud,
              m.adAttribute == nil, m.minAutoremoveOrClearTimeout == nil, !m.containsSecretMedia, !m.isCopyProtected(),
              !m.attributes.contains(where: { $0 is RestrictedContentMessageAttribute || $0 is EphemeralMessageAttribute }),
              !m.media.contains(where: { $0 is TelegramMediaAction || $0 is TelegramMediaPaidContent || $0 is TelegramMediaInvoice || $0 is TelegramMediaExpiredContent }) else { return nil }
        let state = GGAntiDeleteMessageState(attributes: m.attributes)
        let mine = !m.flags.contains(.Incoming)
        if state.deleted != nil && !(mine ? GGAntiDeleteSettings.keepOwn.value : GGAntiDeleteSettings.enabled.value) { return nil }
        let sent = Int(m.timestamp)
        let edit = Int(m.attributes.compactMap { ($0 as? EditedMessageAttribute)?.date }.first ?? m.timestamp)
        var versions = [PhantomMoment]()
        if GGAntiDeleteSettings.editHistory.value, let history = state.history {
            for v in history.versions {
                versions.append(PhantomMoment(at: Int(v.date), body: v.text, media: v.mediaDescription ?? ""))
            }
        }
        let uid = m.author?.id.id._internalGetInt64Value() ?? 0
        var info = ["ID сообщения · \(m.id.id)", "ID чата · \(m.id.peerId.id._internalGetInt64Value())", "Отправлено · \(phantomDate(sent))"]
        if uid != 0 { info.append("ID отправителя · \(uid)") }
        if edit > sent { info.append("Правка · \(phantomDate(edit))") }
        if let removed = state.deleted { info.append("Удалено · \(phantomDate(Int(removed.deletedAt)))") }
        if let origin = m.forwardInfo {
            if let author = origin.author { info.append("Переслано от · \(author.id.id._internalGetInt64Value())") }
            else { info.append("Источник пересылки скрыт") }
        }
        var kind = "текст"
        for media in m.media {
            if let file = media as? TelegramMediaFile {
                kind = file.isVoice ? "голосовые" : (file.isVideo ? "видео" : "файлы")
                info.append(file.fileName ?? kind)
                info.append(file.mimeType)
                if let size = file.size { info.append("\(size) байт") }
                if let duration = file.duration { info.append("\(duration) с") }
            } else if let image = media as? TelegramMediaImage, let best = largestImageRepresentation(image.representations) {
                kind = "фото"
                info.append("\(best.dimensions.width) × \(best.dimensions.height)")
            }
        }
        var targets = [String]()
        for case let attribute as TextEntitiesMessageAttribute in m.attributes {
            for entity in attribute.entities {
                if case let .TextUrl(url) = entity.type { targets.append(url) }
            }
        }
        versions.append(PhantomMoment(at: max(sent,edit), body: m.text, media: kind))
        return PhantomEntry(id: m.id.id, sender: uid, mine: mine, sent: sent, removed: state.deleted.map { Int($0.deletedAt) }, versions: versions, kind: kind, details: info, targets: targets)
    }
    private func phantomDate(_ time: Int) -> String {
        DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double(time)), dateStyle: .medium, timeStyle: .medium)
    }
    private func phantomWindow() -> [PhantomEntry] {
        var entries = [PhantomEntry]()
        self.chatDisplayNode.historyNode.forEachMessageInCurrentHistoryView { m in
            if let entry = self.phantomEntry(m) { entries.append(entry) }
            return true
        }
        return entries
    }
    private func phantomHistory(_ panel: PhantomSheet, mode: String) {
        guard let peer = self.chatLocation.peerId, let session = phantomLocal else { return }
        let thread = self.chatLocation.threadId
        let edits = GGAntiDeleteSettings.editHistory.value
        let deletions = GGAntiDeleteSettings.enabled.value || GGAntiDeleteSettings.keepOwn.value
        panel.report(["Чтение локальной истории…"])
        let _ = (context.account.postbox.transaction { transaction -> [Message] in
            var events = [GGAntiDeleteLogEntry]()
            if edits { events += GGAntiDeleteIndexStore.readLog(transaction, kind: .edited, peerId: peer).entries }
            if deletions { events += GGAntiDeleteIndexStore.readLog(transaction, kind: .deleted, peerId: peer).entries }
            var seen = Set<Int32>()
            var result = [Message]()
            for event in events.sorted(by: { $0.time > $1.time }) {
                guard !event.isArchiveOnly, event.namespace == Namespaces.Message.Cloud,
                      thread == nil || thread == event.threadId, seen.insert(event.id).inserted else { continue }
                let id = MessageId(peerId: peer, namespace: event.namespace, id: event.id)
                if let m = transaction.getMessage(id), thread == nil || m.threadId == thread { result.append(m) }
                if result.count >= 250 { break }
            }
            return result
        } |> deliverOnMainQueue).startStandalone(next: { [weak self,weak panel,weak session] history in
            guard let self, let panel, let session, self.phantomLocal === session,
                  self.phantomAllowed, self.chatLocation.peerId == peer, self.chatLocation.threadId == thread else { return }
            var entries = self.phantomWindow()
            var seen = Set(entries.map { $0.id })
            for message in history where seen.insert(message.id.id).inserted {
                if let entry = self.phantomEntry(message) { entries.append(entry) }
            }
            if mode == "rewind" { panel.rewind(entries) }
            else { panel.find(entries, journal: mode == "events") }
        })
    }
    private func phantomSheet(_ title: String) -> PhantomSheet? {
        guard let local = phantomLocal, local.visible, let peer = self.chatLocation.peerId else { return nil }
        let panel = PhantomSheet(title,local)
        panel.jump = { [weak self] id in self?.phantomGo(id) }
        panel.restore = { [weak self] text in
            guard let self, self.phantomAllowed else { return }
            let state = self.presentationInterfaceState.interfaceState
            guard state.editMessage == nil, state.forwardMessageIds == nil, state.composeInputState.content.allMedia.isEmpty else {
                if let anchor = self.phantomLocal?.presenter() {
                    let alert = UIAlertController(title: "Сначала завершите редактирование или отправку вложений", message: "Черновик сохранён.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    anchor.present(alert, animated: true)
                }
                return
            }
            let result = NSMutableAttributedString(attributedString: state.composeInputState.inputText)
            if result.length != 0 { result.append(NSAttributedString(string: "\n")) }
            result.append(NSAttributedString(string: text))
            self.updateTextInputState(ChatTextInputState(inputText: result))
        }
        panel.retention = { value in
            if let value { GGAntiDeleteSettings.autoClear.set(value) }
            return GGAntiDeleteSettings.autoClear.value
        }
        let account = self.context.account.id.gg
        panel.security = { key,value in
            let setting = key == "lock" ? GGSecuritySharedSettings.privateChatLocks : GGSecuritySharedSettings.privatePreviews
            var set = setting.value(for: account)
            if let value {
                if value { set.insert(peer.ggKey) } else { set.remove(peer.ggKey) }
                setting.set(set, for: account)
            }
            return set.contains(peer.ggKey)
        }
        return panel
    }
    private func phantomAction(_ text: String, _ symbol: String, _ block: @escaping (ChatControllerImpl) -> Void) -> ContextMenuItem {
        .action(ContextMenuActionItem(text: text, icon: { theme in
            UIImage(systemName: symbol)?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
        }, action: { [weak self, weak session = self.phantomLocal] _, finish in
            finish(.dismissWithoutContent)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                guard let self, let session, self.phantomLocal === session, session.visible, self.phantomAvailable else { return }
                block(self)
            }
        }))
    }
    private func phantomSubmenu(_ text: String, _ items: [ContextMenuItem]) -> ContextMenuItem {
        .action(ContextMenuActionItem(text: text, icon: { theme in
            UIImage(systemName: "chevron.right")?.withTintColor(theme.contextMenu.primaryColor, renderingMode: .alwaysOriginal)
        }, action: { controller, _ in
            let back = ContextMenuItem.action(ContextMenuActionItem(text: "Назад", icon: { _ in nil }, action: { c,_ in c?.popItems() }))
            controller?.pushItems(items: .single(ContextController.Items(content: .list([back,.separator] + items))))
        }))
    }
    func phantomCondensed() -> [ContextMenuItem] {
        let options = phantomChatItems()
        guard !options.isEmpty else { return [] }
        if options.count == 1 { return [.separator] + options }
        return [.separator,phantomSubmenu("История и инструменты чата",Array(options.dropLast())),options[options.count-1]]
    }
    func phantomConfirm(_ title: String, _ details: String, proceed: @escaping () -> Void) -> Bool {
        guard let local = phantomLocal, local.visible, let anchor = local.presenter() else { return false }
        let sheet = UIAlertController(title: title, message: details, preferredStyle: .alert)
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        sheet.addAction(UIAlertAction(title: "Продолжить", style: .default) { [weak self,weak local] _ in
            guard let self, let local, self.phantomLocal === local, local.visible else { return }
            self.phantomOpening = true
            defer { self.phantomOpening = false }
            proceed()
        })
        anchor.present(sheet, animated: true)
        return true
    }
    func phantomChatItems() -> [ContextMenuItem] {
        guard phantomAvailable, let local = phantomLocal else { return [] }
        var items = [ContextMenuItem]()
        if phantomAllowed {
            for (key,name,icon) in [("find","Поиск по версиям","magnifyingglass"),("events","Журнал изменений","clock"),("rewind","Перемотать чат","gobackward"),("memory","Заметки и черновики","bookmark"),("vault","Личный сейф","lock.shield"),("replay","Создать видео из реплик","film")] {
                items.append(phantomAction(name,icon) { owner in
                    guard owner.phantomAllowed, let panel = owner.phantomSheet(name) else { return }
                    panel.show()
                    switch key {
                    case "memory","vault": panel.memory(vault: key == "vault")
                    case "replay":
                        let entries = owner.phantomWindow()
                        panel.replayCheck = { [weak owner] ids in
                            guard let owner, owner.phantomAllowed else { return false }
                            let latest = owner.phantomWindow()
                            return ids.allSatisfy { id in
                                guard let row = latest.first(where: { $0.id == id }), row.removed == nil,
                                      let old = entries.first(where: { $0.id == id }) else { return false }
                                return row.current == old.current
                            }
                        }
                        panel.replay(entries)
                    default: owner.phantomHistory(panel, mode: key)
                    }
                })
            }
            if local.store.flag("position"), let id = Int32(exactly: local.store.number("anchor")), id > 0 {
                items.append(phantomAction("К месту чтения","book") { $0.phantomGo(id) })
            }
        }
        items.append(phantomAction("Приватность и правила чата","slider.horizontal.3") { owner in
            let panel = owner.phantomSheet("Приватность и правила")
            panel?.preferences()
            panel?.show()
        })
        return items
    }
    func phantomMessageItems(_ message: Message) -> [ContextMenuItem] {
        guard let entry = phantomEntry(message), phantomLocal != nil else { return [] }
        let id = message.id
        let file = message.media.compactMap { $0 as? TelegramMediaFile }.first
        let image = message.media.compactMap { $0 as? TelegramMediaImage }.first
        let name = file?.fileName ?? ""
        var options = [ContextMenuItem]()
        func option(_ title: String, _ icon: String, _ task: @escaping (ChatControllerImpl,PhantomSheet,Message) -> Void) -> ContextMenuItem {
            phantomAction(title,icon) { owner in
                guard let current = owner.chatDisplayNode.historyNode.messageInCurrentHistoryView(id)?._asMessage(),
                      let fresh = owner.phantomEntry(current), fresh.current == entry.current, fresh.removed == entry.removed,
                      let panel = owner.phantomSheet(title) else { return }
                panel.show()
                task(owner,panel,current)
            }
        }
        if entry.changed || entry.removed != nil {
            options.append(option("История сообщения","clock") { _,panel,_ in panel.history(entry) })
        }
        options.append(option("Сведения о сообщении","info.circle") { _,panel,_ in
            panel.report(entry.details + entry.targets.map { "Адрес под текстом\n" + $0 })
        })
        if !entry.text.isEmpty || file != nil {
            options.append(option("Проверить текст и ссылки","shield") { _,panel,_ in
                panel.report(PhantomRadar.report(entry.text, hidden: entry.targets, file: name))
            })
        }
        if entry.removed == nil {
            options.append(option("Личная заметка","square.and.pencil") { _,panel,_ in
                panel.report(["Заметка привязана к этому сообщению и видна только вам."])
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak panel] in panel?.note(entry.id) }
            })
            if !message.text.isEmpty {
                options.append(option("Сохранить текст в сейф","lock") { _,panel,m in
                    panel.memory(vault: true, save: PhantomRecord("Текст",m.text,message: entry.id))
                })
            }
        }
        if image != nil || file != nil {
            for save in [false,true] where !save || entry.removed == nil {
                let title = save ? "Вложение в сейф" : (image == nil ? "Хеш и кодеки" : "QR и хеш фотографии")
                options.append(option(title,save ? "lock" : "qrcode") { owner,panel,m in
                    owner.phantomFile(m, panel: panel, save: save)
                })
            }
        }
        let inline = entry.changed || entry.removed != nil ? 2 : 1
        let more = Array(options.dropFirst(inline))
        if more.isEmpty { return options }
        return Array(options.prefix(inline)) + [phantomSubmenu("Ещё с сообщением", more)]
    }
    private func phantomFile(_ message: Message, panel: PhantomSheet, save: Bool) {
        let photo = message.media.compactMap { $0 as? TelegramMediaImage }.first
        let file = message.media.compactMap { $0 as? TelegramMediaFile }.first
        guard let resource = file?.resource ?? photo.flatMap({ largestImageRepresentation($0.representations)?.resource }) else { panel.report(["Нет вложения"]); return }
        panel.report(["Чтение локального файла…"])
        let _ = (context.engine.resources.data(resource: EngineMediaResource(resource), incremental: true)
            |> take(1) |> deliverOnMainQueue).startStandalone(next: { [weak self,weak panel] data in
                guard data.isComplete else { panel?.report(["Откройте и загрузите файл в чате, затем повторите."]); return }
                DispatchQueue.global(qos: .userInitiated).async {
                    let url = URL(fileURLWithPath: data.path)
                    let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? Int.max
                    let bytes = save && size <= 8 * 1024 * 1024 ? try? Data(contentsOf: url) : nil
                    let report = save ? [] : PhantomMedia.report(data.path, image: photo != nil)
                    DispatchQueue.main.async { [weak self, weak panel] in
                        guard let self, let panel, panel.view.window != nil, self.phantomAllowed,
                              let current = self.chatDisplayNode.historyNode.messageInCurrentHistoryView(message.id)?._asMessage(),
                              let fresh = self.phantomEntry(current), !save || fresh.removed == nil else { panel?.report(["Файл недоступен"]); return }
                        if !save { panel.report(report) }
                        else if let bytes { panel.memory(vault: true, save: PhantomRecord("Файл",file?.fileName ?? "Фото",message: message.id.id,file: bytes)) }
                        else { panel.report(["В сейф можно сохранить загруженный файл до 8 МБ."]) }
                    }
                }
            })
    }
}
