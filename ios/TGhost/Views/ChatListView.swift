import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var path: [ChatSummary] = []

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
        }

    }

    private var chatList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(query.isEmpty ? model.chats : model.searchResults) { chat in
                    NavigationLink(value: chat) {
                        ChatRow(chat: chat)
                    }
                    .buttonStyle(.plain)

                    Rectangle()
                        .fill(Color.white.opacity(0.05))
                        .frame(height: 0.5)
                        .padding(.leading, 74)
                }
            }
            .padding(.bottom, 24)
        }
        .refreshable { model.loadChats() }
    }

    private var emptyState: some View {
        Group {
            if model.chatsLoaded {
                ContentUnavailableView("Нет чатов", systemImage: "bubble.left", description: Text("Откройте переписку через вкладку Контакты."))
            } else {
                VStack(spacing: 12) {
                    ProgressView("Загрузка чатов…")
                    Button("Повторить") { model.loadChats() }
                }
            }
        }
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
