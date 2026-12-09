import SwiftUI
import PhotosUI

struct ChatView: View {
    let chat: ChatSummary

    @EnvironmentObject private var model: AppModel
    @State private var draft = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var viewingPhoto: String?
    @State private var deleting: MessageItem?
    @State private var editing: MessageItem?
    @State private var forwarding: MessageItem?
    @State private var reportingMessage: MessageItem?
    @State private var showingChatInfo = false
    @State private var photoLoading = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var composerFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if let typing = model.typingText { Text(typing).font(.caption).foregroundStyle(.secondary) }
            if let reply = model.replyTarget {
                HStack {
                    Text("Ответ: " + reply.preview).lineLimit(1).font(.caption)
                    Spacer()
                    Button("Отмена") { model.replyTarget = nil }
                }.padding(.horizontal)
            }
            transcript
            composer
        }
        .background(Palette.obsidian.ignoresSafeArea())
        .navigationTitle(chat.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingChatInfo = true } label: { Image(systemName: "info.circle") }
                    .accessibilityLabel("Информация о чате")
            }
        }
        .sheet(isPresented: $showingChatInfo) { ChatInfoView(chat: chat).environmentObject(model) }
        .sheet(item: $reportingMessage) { message in
            ReportView(chat: chat, messageIds: [message.id]).environmentObject(model)
                .onAppear { model.reportChat(chat.id, messageIds: [message.id]) }
        }
        .onAppear {
            model.openChat(chat)
            draft = model.draft(for: chat.id)
        }
        .onDisappear {
            model.saveDraft(draft, chatId: chat.id)
            model.closeChat(chatId: chat.id)
        }
        .onChange(of: model.textSendReceipt) { _, receipt in
            if let receipt, receipt.chatId == chat.id, receipt.text == draft { draft = "" }
        }
        .onChange(of: model.textSendFailure) { _, failure in
            if let failure, failure.chatId == chat.id, draft.isEmpty { draft = failure.text }
        }
        .onChange(of: draft) { _, value in
            model.saveDraft(value, chatId: chat.id)
            model.userTyping()
        }
        .onChange(of: selectedPhoto) { _, item in
            guard let item else { return }
            photoLoading = true
            Task { @MainActor in
                defer { photoLoading = false; selectedPhoto = nil }
                do {
                    guard let data = try await item.loadTransferable(type: Data.self),
                          let image = UIImage(data: data),
                          let jpeg = image.jpegData(compressionQuality: 0.85) else {
                        model.errorText = "Не удалось прочитать фотографию"; return
                    }
                    guard model.currentChat?.id == chat.id else { return }
                    model.sendPhoto(jpeg)
                } catch { model.errorText = "Не удалось загрузить фотографию" }
            }
        }
        .sheet(isPresented: Binding(get: { viewingPhoto != nil }, set: { if !$0 { viewingPhoto = nil } })) {
            if let path = viewingPhoto {
                NavigationStack {
                    LocalImage(path: path, contentMode: .fit)
                        .navigationTitle("Фото")
                        .toolbar { Button("Готово") { viewingPhoto = nil } }
                }
            }
        }
        .sheet(item: $editing) { message in
            EditMessageView(message: message) { model.editMessage(message, text: $0); editing = nil }
                .environmentObject(model)
        }
        .sheet(item: $forwarding) { message in
            ForwardMessageView(message: message).environmentObject(model)
        }
        .confirmationDialog("Удалить сообщение?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            if let item = deleting {
                Button("Удалить у меня", role: .destructive) { model.deleteMessage(item, revoke: false); deleting = nil }
                if item.isOutgoing {
                    Button("Удалить для всех", role: .destructive) { model.deleteMessage(item, revoke: true); deleting = nil }
                }
            }
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if model.loadingHistory { ProgressView() }
                    if model.hasMoreHistory {
                        Button("Предыдущие сообщения") { model.loadOlderMessages() }
                            .disabled(model.loadingHistory)
                    }
                    ForEach(model.messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                            .onTapGesture {
                                if message.kind == .photo {
                                    if let path = message.photoPath ?? message.mediaPath { viewingPhoto = path }
                                    else { model.downloadMedia(message) }
                                } else if message.mediaPath == nil,
                                          message.mediaFileId != nil || message.photoFileId != nil {
                                    model.downloadMedia(message)
                                }
                            }
                            .contextMenu {
                                Button("Ответить", systemImage: "arrowshape.turn.up.left") {
                                    model.replyTarget = ReplyTarget(id: message.id, sender: message.senderName ?? chat.title, preview: message.text)
                                    composerFocused = true
                                }
                                Button("Переслать", systemImage: "arrowshape.turn.up.right") { forwarding = message }
                                Button(message.isPinned ? "Открепить сообщение" : "Закрепить сообщение", systemImage: message.isPinned ? "pin.slash" : "pin") { model.toggleMessagePinned(message) }
                                Button("👍 Реакция") { model.toggleReaction(item: message, emoji: "👍") }
                                Button("❤️ Реакция") { model.toggleReaction(item: message, emoji: "❤️") }
                                Button("🔥 Реакция") { model.toggleReaction(item: message, emoji: "🔥") }
                                Button("Пожаловаться", systemImage: "exclamationmark.bubble", role: .destructive) { reportingMessage = message }
                                if message.isOutgoing && message.kind == .text {
                                    Button("Редактировать", systemImage: "pencil") { editing = message }
                                }
                                if message.canSave {
                                    Button("Копировать", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
                                }
                                Button("Удалить", systemImage: "trash", role: .destructive) { deleting = message }
                            }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.messages.last?.id) { _, _ in
                scrollToBottom(proxy)
            }
            .onAppear {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    scrollToBottom(proxy)
                }
            }
        }
    }

    private var composer: some View {
        HStack(spacing: 10) {
            PhotosPicker(selection: $selectedPhoto, matching: .images) {
                Image(systemName: "photo").frame(width: 44, height: 44)
            }
            .disabled(photoLoading || model.isSending)
            .accessibilityLabel("Отправить фотографию")
            SendDocumentButton { model.sendDocument($0) }
                .disabled(model.isSending)
                .frame(width: 32, height: 44)
            TextField("Сообщение", text: $draft, axis: .vertical)
                .focused($composerFocused)
                .lineLimit(1...5)
                .font(.system(size: 15))
                .foregroundStyle(Palette.softWhite)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.8)
                )

            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Palette.obsidian)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(canSend ? Palette.emerald : Palette.titanium))
            }
            .disabled(!canSend)
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("chat.send")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private var canSend: Bool {
        !model.isSending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func send() {
        model.sendMessage(draft, chatId: chat.id)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        guard let last = model.messages.last else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
            proxy.scrollTo(last.id, anchor: .bottom)
        }
    }
}

struct ForwardMessageView: View {
    let message: MessageItem
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List(filteredChats) { chat in
                Button {
                    model.forwardMessage(message, to: chat.id)
                    dismiss()
                } label: {
                    HStack {
                        Avatar(title: chat.title, seed: chat.id, photoPath: chat.photoPath, size: 36)
                        Text(chat.title).lineLimit(1)
                    }
                }
            }
            .navigationTitle("Переслать")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
    }

    private var filteredChats: [ChatSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.isEmpty { return model.chats }
        return model.chats.filter { $0.title.lowercased().contains(trimmed) }
    }
}

struct EditMessageView: View {
    let message: MessageItem
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form { TextField("Сообщение", text: $text, axis: .vertical).lineLimit(3...12) }
                .navigationTitle("Редактировать")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Сохранить") { onSave(text); dismiss() }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onAppear { text = message.text }
        }
    }
}

struct MessageBubble: View {
    let message: MessageItem
    @EnvironmentObject private var model: AppModel
    @State private var showSenderProfile = false

    @ViewBuilder
    private var messageMedia: some View {
        switch message.kind {
        case .photo:
            if let path = message.photoPath ?? message.mediaPath {
                LocalImage(path: path, contentMode: .fit)
                    .frame(maxWidth: 260, maxHeight: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                Label("Нажмите, чтобы загрузить фото", systemImage: "photo").font(.caption)
            }
        case .video, .animation, .videoNote:
            if let path = message.mediaPath {
                VideoMessageView(path: path, maxHeight: message.kind == .videoNote ? 240 : 300)
                    .frame(maxWidth: message.kind == .videoNote ? 240 : 280)
            } else if let path = message.thumbnailPath ?? message.photoPath {
                LocalImage(path: path, contentMode: .fit).frame(maxWidth: 260, maxHeight: 300)
            } else {
                Label("Нажмите, чтобы загрузить видео", systemImage: "video").font(.caption)
            }
        case .sticker:
            if let path = message.mediaPath {
                StickerView(path: path, format: message.stickerFormat, emoji: message.stickerEmoji)
            } else if let path = message.thumbnailPath {
                LocalImage(path: path, contentMode: .fit).frame(width: 180, height: 180)
            } else {
                Text(message.stickerEmoji.isEmpty ? "Стикер" : message.stickerEmoji + " Стикер").font(.caption)
            }
        case .voice, .audio:
            if let path = message.mediaPath {
                VoiceMessageView(path: path, duration: message.duration, title: message.fileName)
            } else {
                Button { model.downloadMedia(message) } label: {
                    Label(message.kind == .voice ? "Голосовое: загрузить" : "Аудио: загрузить", systemImage: "waveform")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }
        case .document:
            if let path = message.mediaPath {
                DocumentMessageView(path: path, fileName: message.fileName, mimeType: message.mimeType)
            } else {
                Button { model.downloadMedia(message) } label: {
                    Label(message.fileName.isEmpty ? "Документ" : message.fileName, systemImage: "doc")
                        .font(.caption)
                        .lineLimit(1)
                }
                .buttonStyle(.plain)
            }
        default:
            EmptyView()
        }
    }

    var body: some View {
        HStack {
            if message.isOutgoing { Spacer(minLength: 50) }

            VStack(alignment: message.isOutgoing ? .trailing : .leading, spacing: 3) {
                if !message.isOutgoing, let senderId = message.senderId, senderId > 0 {
                    Button { showSenderProfile = true } label: {
                        Text(message.senderName ?? "Открыть профиль")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Palette.emerald)
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .sheet(isPresented: $showSenderProfile) { ProfileView(userId: senderId).environmentObject(model) }
                }

                messageMedia
                if let preview = message.replyPreview {
                    Text("↪ " + preview).font(.caption).lineLimit(2).foregroundStyle(.secondary)
                }
                if !message.reactions.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(message.reactions) { reaction in
                            Button { model.toggleReaction(item: message, emoji: reaction.emoji) } label: {
                                Text("\(reaction.emoji.isEmpty ? "✨" : reaction.emoji) \(reaction.totalCount)")
                                    .font(.caption2)
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(Capsule().fill(reaction.isChosen ? Palette.emerald.opacity(0.35) : Color.white.opacity(0.08)))
                            }
                            .buttonStyle(.plain)
                            .disabled(reaction.type != "reactionTypeEmoji" || reaction.emoji.isEmpty)
                        }
                    }
                }
                if message.text.isEmpty {
                    if message.kind != .photo {
                        Text("Неподдерживаемое сообщение")
                            .font(.system(size: 14))
                            .foregroundStyle(message.isOutgoing ? Palette.obsidian : Palette.softWhite)
                    }
                } else {
                    FormattedTextView(
                        text: message.text,
                        entities: message.formattedEntities,
                        color: message.isOutgoing ? Palette.obsidian : Palette.softWhite
                    )
                }

                HStack(spacing: 4) {
                    if message.isEdited { Text("изм.").font(.caption2) }
                    if message.isPinned { Image(systemName: "pin.fill").font(.caption2).accessibilityLabel("Закреплено") }
                    Text(Self.time.string(from: message.date))
                        .font(.system(size: 9))
                    if message.isOutgoing {
                        Image(systemName: message.sendFailed ? "exclamationmark.circle" : message.isPending ? "clock" : message.isUnread ? "checkmark" : "checkmark.circle.fill")
                            .font(.system(size: 8, weight: .bold))
                    }
                }
                .foregroundStyle(message.isOutgoing ? Palette.obsidian.opacity(0.6) : Palette.silver)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(message.isOutgoing ? Palette.emerald : Palette.graphite)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(message.isOutgoing ? 0 : 0.07), lineWidth: 0.8)
            )

            if !message.isOutgoing { Spacer(minLength: 50) }
        }
    }

    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
