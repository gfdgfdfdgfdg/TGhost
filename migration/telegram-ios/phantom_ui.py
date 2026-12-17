"""Native TelegramUI adapter for the pinned Ghostgram checkout; fail before writing on source drift."""
from pathlib import Path
import sys


def install(ui: Path, source: Path):
    paths = {
        "chat": "submodules/TelegramUI/Sources/ChatController.swift",
        "nav": "submodules/TelegramUI/Sources/Chat/UpdateChatPresentationInterfaceState.swift",
        "menu": "submodules/TelegramUI/Sources/Chat/ChatControllerOpenMessageContextMenu.swift",
        "bot": "submodules/TelegramUI/Sources/Chat/ChatControllerOpenPeer.swift",
        "peer": "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/PeerInfoScreen.swift",
        "list": "submodules/ChatListUI/Sources/ChatListController.swift",
        "sec": "Ghostgram/Features/Shared/Sources/Security/GGSecuritySharedSettings.swift",
        "protect": "Ghostgram/Features/Shared/Sources/Security/GGChatProtection.swift",
        "lock": "Ghostgram/Features/Security/Sources/ChatLock/GGChatLock.swift",
        "lockh": "Ghostgram/Features/Security/Sources/ChatLock/GGChatLockHandlers.swift",
        "node": "submodules/TelegramUI/Sources/ChatControllerNode.swift",
    }
    files = {key: (source / path).read_text() for key, path in paths.items()}

    def patch(key, anchor, replacement, expected=1):
        count = files[key].count(anchor)
        if count != expected:
            raise RuntimeError(f"{paths[key]}: {anchor[:70]!r} expected {expected} times, got {count}")
        files[key] = files[key].replace(anchor, replacement)

    def extend_more(key, signature):
        # Pass extra UIKit menu items across module boundaries. Other callers keep their original menu.
        patch(key, signature, signature.replace("gesture: ContextGesture?)", "gesture: ContextGesture?, extraItems: [ContextMenuItem] = [])"))
        text = files[key]
        start = text.index(signature.split("(")[0] + "(")
        marker = "ContextController.Items(content: .list(items))"
        end = text.index(marker, start)
        if end - start > 12000 or "var items: [ContextMenuItem]" not in text[start:end]:
            raise RuntimeError(f"Unknown menu body in {key}")
        files[key] = text[:end] + text[end:].replace(marker, "ContextController.Items(content: .list(items + extraItems))", 1)

    patch("chat", "    var chatInfoNavigationButton: ChatNavigationButton?",
          r"""    var chatInfoNavigationButton: ChatNavigationButton?
    var phantomLocal: PhantomSession?
    private var phantomScope = ""
    private var phantomTitle: UILabel?
    private var phantomOpening = false""")
    patch("chat", "        GGChatScreenHooks.notify(.willAppear, screen: ggChatScreen(self))",
          r"""        GGChatScreenHooks.notify(.willAppear, screen: ggChatScreen(self))
        self.phantomConnect()""")
    patch("chat", "        GGChatScreenHooks.notify(.willDisappear, screen: ggChatScreen(self))",
          r"""        GGChatScreenHooks.notify(.willDisappear, screen: ggChatScreen(self))
        self.phantomLeave()""")
    patch("chat", "self.chatLocation = updatedChatLocation",
          r"""self.phantomLeave()
            self.chatLocation = updatedChatLocation
            self.phantomConnect()""", 3)
    patch("nav", "    selfController.presentationInterfaceState = updatedChatPresentationInterfaceState",
          r"""    selfController.presentationInterfaceState = updatedChatPresentationInterfaceState
    selfController.phantomDraft()""")
    patch("nav", "        var rightBarButtonsUpdated = false",
          r"""        if self.phantomAvailable, presentationInterfaceState.interfaceState.selectionState == nil,
           presentationInterfaceState.search == nil, self.secondaryRightNavigationButton == nil,
           let more = self.moreInfoNavigationButton,
           self.rightNavigationButton == nil || self.rightNavigationButton?.buttonItem === self.chatInfoNavigationButton?.buttonItem {
            rightBarButtons.append(more.buttonItem)
        }
        var rightBarButtonsUpdated = false""")
    patch("menu", "                actions.context = self.context",
          r"""                if !selectAll || updatedMessages.count == 1 {
                    if case let .list(original) = actions.content {
                        let additional = self.phantomMessageItems(topMessage)
                        if !additional.isEmpty { actions.content = .list(original + [.separator] + additional) }
                    }
                }
                actions.context = self.context""")
    patch("chat", "                let contextController = makeContextController(presentationData: strongSelf.presentationData, source: source, items: items |> map { ContextController.Items(content: .list($0)) }, gesture: gesture)",
          r"""                let privateActions = strongSelf.phantomCondensed()
                let contextController = makeContextController(presentationData: strongSelf.presentationData, source: source, items: items |> map { ContextController.Items(content: .list($0 + privateActions)) }, gesture: gesture)""")
    patch("chat", r"""            if peerId == self.context.account.peerId {
                PeerInfoScreenImpl.openSavedMessagesMoreMenu(context: self.context, sourceController: self, isViewingAsTopics: false, sourceView: self.navigationBar?.navigationButtonContextContainer(sourceView: sourceNode.view) ?? sourceNode.view, gesture: gesture)
            } else if peerId.namespace == Namespaces.Peer.CloudUser {
                self.openBotForumMoreMenu(sourceView: self.navigationBar?.navigationButtonContextContainer(sourceView: sourceNode.view) ?? sourceNode.view, gesture: gesture)
            } else {
                ChatListControllerImpl.openMoreMenu(context: self.context, peerId: peerId, sourceController: self, isViewingAsTopics: false, sourceView: sourceNode.view, gesture: gesture)
            }""",
          r"""            if self.rightNavigationButton?.buttonItem !== self.moreInfoNavigationButton?.buttonItem,
               self.secondaryRightNavigationButton?.buttonItem !== self.moreInfoNavigationButton?.buttonItem {
                var actions = [self.phantomAction("Поиск по чату","magnifyingglass") { owner in
                    owner.interfaceInteraction?.beginMessageSearch(.everything,"")
                }]
                actions.append(.separator)
                actions.append(contentsOf: self.phantomChatItems())
                let origin = self.navigationBar?.navigationButtonContextContainer(sourceView: sourceNode.view) ?? sourceNode.view
                let source = ChatControllerContextReferenceContentSource(controller: self, sourceView: origin, insets: .zero)
                let controller = makeContextController(presentationData: self.presentationData, source: .reference(source), items: .single(ContextController.Items(content: .list(actions))), gesture: gesture)
                self.presentInGlobalOverlay(controller)
                return
            }
            if peerId == self.context.account.peerId {
                PeerInfoScreenImpl.openSavedMessagesMoreMenu(context: self.context, sourceController: self, isViewingAsTopics: false, sourceView: self.navigationBar?.navigationButtonContextContainer(sourceView: sourceNode.view) ?? sourceNode.view, gesture: gesture, extraItems: self.phantomCondensed())
            } else if peerId.namespace == Namespaces.Peer.CloudUser {
                self.openBotForumMoreMenu(sourceView: self.navigationBar?.navigationButtonContextContainer(sourceView: sourceNode.view) ?? sourceNode.view, gesture: gesture, extraItems: self.phantomCondensed())
            } else {
                ChatListControllerImpl.openMoreMenu(context: self.context, peerId: peerId, sourceController: self, isViewingAsTopics: false, sourceView: sourceNode.view, gesture: gesture, extraItems: self.phantomCondensed())
            }""")
    extend_more("bot", "    func openBotForumMoreMenu(sourceView: UIView, gesture: ContextGesture?) {")
    extend_more("peer", "    public static func openSavedMessagesMoreMenu(context: AccountContext, sourceController: ViewController, isViewingAsTopics: Bool, sourceView: UIView, gesture: ContextGesture?) {")
    extend_more("list", "    public static func openMoreMenu(context: AccountContext, peerId: EnginePeer.Id, sourceController: ViewController, isViewingAsTopics: Bool, sourceView: UIView, gesture: ContextGesture?) {")
    patch("chat", "            if let request = walletTonConnectRequestRoute(message: message, accountPeerId: self.context.account.peerId) {",
          r"""            if !self.phantomOpening, self.phantomLocal?.store.flag("files") == true, self.phantomAllowed,
               let file = message.media.compactMap({ $0 as? TelegramMediaFile }).first,
               !file.isVoice, !file.isVideo, !file.isSticker, let name = file.fileName {
                let report = PhantomRadar.report(name, hidden: [], file: name)
                if self.phantomConfirm("Открыть документ?", ([name] + report).joined(separator: "\n"), proceed: { [weak self] in
                    let _ = self?.controllerInteraction?.openMessage(message, params)
                }) { return true }
            }
            if let request = walletTonConnectRequestRoute(message: message, accountPeerId: self.context.account.peerId) {""")
    patch("chat", "            let concealed = urlData.concealed",
          r"""            if !strongSelf.phantomOpening, strongSelf.phantomLocal?.store.flag("links") == true, strongSelf.phantomAllowed {
                let report = PhantomRadar.report(url, hidden: urlData.concealed ? [url] : [], file: "")
                if strongSelf.phantomConfirm("Проверка ссылки", ([String(url.prefix(320))] + report).joined(separator: "\n"), proceed: { [weak strongSelf] in
                    strongSelf?.controllerInteraction?.openUrl(urlData)
                }) { return }
            }
            let concealed = urlData.concealed""")
    patch("sec", "public enum GGSecuritySharedSettings {",
          r"""public enum GGSecuritySharedSettings {
    public static let privateChatLocks = GGAccountSetting<Set<GGPeerKey>>("security.privateChatLocks", default: [], flags: [.extensions, .noExport])
    public static let privatePreviews = GGAccountSetting<Set<GGPeerKey>>("security.privatePreviews", default: [], flags: [.extensions, .noExport])""")
    patch("sec", "        let _ = GGSecuritySharedSettings.chatLockPeers",
          r"""        let _ = GGSecuritySharedSettings.chatLockPeers
        let _ = GGSecuritySharedSettings.privateChatLocks
        let _ = GGSecuritySharedSettings.privatePreviews""")
    patch("protect", "        let key = peerId.ggKey",
          r"""        let key = peerId.ggKey
        if GGSecuritySharedSettings.privateChatLocks.value(for: account).contains(key) || GGSecuritySharedSettings.privatePreviews.value(for: account).contains(key) { return true }""")
    patch("lock", "        if !GGSecuritySharedSettings.chatLockEnabled.value {",
          r"""        if GGSecuritySharedSettings.privateChatLocks.value(for: account).contains(peerId.ggKey) { return true }
        if !GGSecuritySharedSettings.chatLockEnabled.value {""")
    patch("lock", "    func hidesContentInLists(account: GGAccountID, peerId: EnginePeer.Id) -> Bool {",
          r"""    func hidesContentInLists(account: GGAccountID, peerId: EnginePeer.Id) -> Bool {
        if GGSecuritySharedSettings.privatePreviews.value(for: account).contains(peerId.ggKey) { return true }""")
    patch("lockh", "            GGSecuritySharedSettings.chatLockPeers.signal(for: account),",
          r"""            GGSecuritySharedSettings.chatLockPeers.signal(for: account),
            GGSecuritySharedSettings.privateChatLocks.signal(for: account),
            GGSecuritySharedSettings.privatePreviews.signal(for: account),""")
    patch("lockh", r"""|> map { enabled, peers, folderPeers, folderUnlocked -> Set<EnginePeer.Id> in
            var result = Set<EnginePeer.Id>()""",
          r"""|> map { enabled, peers, privateLocks, hidden, folderPeers, folderUnlocked -> Set<EnginePeer.Id> in
            var result = Set<EnginePeer.Id>()
            for key in privateLocks.union(hidden) { result.insert(PeerId(ggKey: key)) }""")
    patch("node", "    private weak var controller: ChatControllerImpl?",
          r"""    private weak var controller: ChatControllerImpl?
    private var phantomConfirmed = false""")
    patch("node", "        if ggInterceptSendCurrentMessage(self, proceed: { [weak self] in self?.sendCurrentMessage(silentPosting: silentPosting, scheduleTime: scheduleTime, repeatPeriod: repeatPeriod, postpone: postpone, messageEffect: messageEffect, sendWithoutFormatting: sendWithoutFormatting, completion: completion) }) { return }",
          r"""        if !self.phantomConfirmed, scheduleTime == nil, repeatPeriod == nil, !postpone, messageEffect == nil,
           let owner = self.controller, owner.phantomAllowed, let local = owner.phantomLocal,
           local.store.number("delay") > 0, let panel = self.textInputPanelNode,
           self.chatPresentationInterfaceState.interfaceState.editMessage == nil,
           self.chatPresentationInterfaceState.interfaceState.postSuggestionState == nil,
           self.chatPresentationInterfaceState.interfaceState.forwardMessageIds == nil,
           self.chatPresentationInterfaceState.interfaceState.replyMessageSubject == nil,
           self.chatPresentationInterfaceState.interfaceState.composeInputState.content.allMedia.isEmpty {
            let input = NSAttributedString(attributedString: panel.inputTextState.inputText)
            let identity = self.chatPresentationInterfaceState.currentSendAsPeerId
            if !input.string.hasPrefix("/"), local.delay(input, valid: { [weak self,weak panel,weak owner,weak local] in
                guard let self, let panel, let owner, let local, owner.phantomAllowed, owner.phantomLocal === local,
                      self.textInputPanelNode === panel, self.chatPresentationInterfaceState.currentSendAsPeerId == identity,
                      panel.inputTextState.inputText.isEqual(to: input) else { return false }
                let state = self.chatPresentationInterfaceState.interfaceState
                return state.editMessage == nil && state.postSuggestionState == nil && state.forwardMessageIds == nil && state.replyMessageSubject == nil && state.composeInputState.content.allMedia.isEmpty
            }, proceed: { [weak self] in
                guard let self else { return }
                self.phantomConfirmed = true
                defer { self.phantomConfirmed = false }
                self.sendCurrentMessage(silentPosting: silentPosting, scheduleTime: scheduleTime, repeatPeriod: repeatPeriod, postpone: postpone, messageEffect: messageEffect, sendWithoutFormatting: sendWithoutFormatting, completion: completion)
            }) { return }
        }
        if ggInterceptSendCurrentMessage(self, proceed: { [weak self] in self?.sendCurrentMessage(silentPosting: silentPosting, scheduleTime: scheduleTime, repeatPeriod: repeatPeriod, postpone: postpone, messageEffect: messageEffect, sendWithoutFormatting: sendWithoutFormatting, completion: completion) }) { return }""")
    patch("protect", "            content.body = GGStrings.Security.Notifications.hiddenText",
          r"""            if GGSecuritySharedSettings.privateChatLocks.value(for: accountId.gg).contains(peerId.ggKey) || GGSecuritySharedSettings.privatePreviews.value(for: accountId.gg).contains(peerId.ggKey) {
                content.title = "EyeGram"
                content.subtitle = ""
            }
            content.body = GGStrings.Security.Notifications.hiddenText""")
    files["chat"] += "\n" + (ui / "telegram_chat.inc").read_text()
    components = ["PhantomCore", "PhantomDevice", "PhantomUI", "PhantomReplay"]
    chat = source / "submodules/TelegramUI/Sources/Chat"
    extras = {chat / (name + ".swift"): (ui / (name + ".swift")).read_text() for name in components}
    for key, path in paths.items():
        (source / path).write_text(files[key])
    for path, data in extras.items():
        path.write_text(data)


if __name__ == "__main__":
    install(Path(__file__).parent, Path(sys.argv[1]))
