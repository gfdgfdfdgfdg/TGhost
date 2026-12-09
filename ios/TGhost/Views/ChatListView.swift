import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var path: [ChatSummary] = []
    @State private var globalSearch = false

    private var displayedChats: [ChatSummary] { query.isEmpty ? model.chats : model.searchResults }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Palette.obsidian.ignoresSafeArea()

                if model.chats.isEmpty {
                    emptyState
                } else {
                    chatList
                }
            }
            .navigationTitle("GHOSTGRAM")
            .searchable(text: $query, prompt: "Поиск чатов")
            .onChange(of: query) { _, value in model.search(value) }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ChatSummary.self) { chat in
                ChatView(chat: chat)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { globalSearch = true } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Глобальный поиск")
                }
            }
            .sheet(isPresented: $globalSearch) { GlobalSearchView().environmentObject(model) }
            .task { model.loadChats() }
        }
    }

    private var chatList: some View {
        VStack(spacing: 0) {
            if let error = model.chatListError, !error.isEmpty {
                chatListErrorBanner(error)
            }
            if displayedChats.isEmpty {
                ContentUnavailableView.search(text: query)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(displayedChats) { chat in
                            NavigationLink(value: chat) {
                                ChatRow(chat: chat)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button(chat.isPinned ? "Открепить" : "Закрепить", systemImage: chat.isPinned ? "pin.slash" : "pin") {
                                    model.setChatPinned(chat.id, pinned: !chat.isPinned)
                                }
                                Button(chat.isMuted ? "Включить уведомления" : "Отключить уведомления", systemImage: chat.isMuted ? "bell" : "bell.slash") {
                                    model.setChatMuted(chat.id, muted: !chat.isMuted)
                                }
                            }
                            .swipeActions(edge: .leading) {
                                Button { model.setChatPinned(chat.id, pinned: !chat.isPinned) } label: { Label(chat.isPinned ? "Открепить" : "Закрепить", systemImage: "pin") }
                                    .tint(Palette.emerald)
                            }
                            .swipeActions(edge: .trailing) {
                                Button { model.setChatMuted(chat.id, muted: !chat.isMuted) } label: { Label(chat.isMuted ? "Unmute" : "Mute", systemImage: chat.isMuted ? "bell" : "bell.slash") }
                                    .tint(Palette.silver)
                            }

                            Rectangle()
                                .fill(Color.white.opacity(0.05))
                                .frame(height: 0.5)
                                .padding(.leading, 74)
                        }
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .refreshable { model.loadChats() }
    }

    private func chatListErrorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
            VStack(alignment: .leading, spacing: 4) {
                Text(message).font(.caption).fixedSize(horizontal: false, vertical: true)
                Button("Повторить") { model.loadChats() }.font(.caption)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.softWhite)
        .padding(12)
        .background(Color.red.opacity(0.16))
    }

    private var emptyState: some View {
        VStack {
            switch model.chatListState {
            case .loading:
                VStack(spacing: 12) {
                    ProgressView("Загрузка чатов…")
                    Button("Повторить") { model.loadChats() }
                }
            case .error(let message):
                VStack(spacing: 12) {
                    ContentUnavailableView(
                        "Не удалось загрузить чаты",
                        systemImage: "exclamationmark.triangle",
                        description: Text(message)
                    )
                    Button("Повторить") { model.loadChats() }
                }
            case .offline:
                VStack(spacing: 12) {
                    ContentUnavailableView(
                        "Нет соединения",
                        systemImage: "wifi.slash",
                        description: Text("Чаты появятся после восстановления сети. Загруженные данные не удаляются.")
                    )
                    Button("Повторить") { model.loadChats() }
                }
            case .empty:
                ContentUnavailableView(
                    "Нет чатов",
                    systemImage: "bubble.left",
                    description: Text("В этом аккаунте пока нет доступных переписок.")
                )
            case .ready:
                ContentUnavailableView("Нет чатов", systemImage: "bubble.left")
            }
            ChatListDiagnosticView()
        }
    }
}

struct ChatListDiagnosticView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Диагностика загрузки (без содержимого переписок)")
                .font(.caption.weight(.semibold))
            ScrollView {
                Text(model.chatListDiagnosticReport)
                    .font(.caption2.monospaced())
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 240)
            HStack {
                Button("Копировать") { UIPasteboard.general.string = model.chatListDiagnosticReport }
                ShareLink(item: model.chatListDiagnosticReport)
            }
            .font(.caption)
        }
        .padding(.top, 12)
    }
}

struct ChatRow: View {
    let chat: ChatSummary

    var body: some View {
        HStack(spacing: 12) {
            Avatar(title: chat.title, seed: chat.id, photoPath: chat.photoPath, size: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(chat.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.softWhite)
                    .lineLimit(1)
                Text(chat.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.silver)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 5) {
                if let date = chat.lastDate {
                    Text(Self.time.string(from: date))
                        .font(.system(size: 10))
                        .foregroundStyle(Palette.silver)
                }
                if chat.unreadCount > 0 {
                    Text("\(chat.unreadCount)")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Palette.obsidian)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Palette.emerald))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private var initials: String {
        let letters = chat.title.prefix(2)
        return String(letters).uppercased()
    }

    private static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}
