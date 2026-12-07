import SwiftUI

struct ChatListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showSettings = false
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
            .navigationTitle("TGhost")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    GhostBadge(active: model.ghostMode)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .foregroundStyle(Palette.softWhite)
                    }
                    .accessibilityIdentifier("settings.open")
                }
            }
            .navigationDestination(for: ChatSummary.self) { chat in
                ChatView(chat: chat)
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    private var chatList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(model.chats) { chat in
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
        VStack(spacing: 12) {
            ProgressView()
                .tint(Palette.emerald)
            Text("Загружаем чаты…")
                .font(.system(size: 12))
                .foregroundStyle(Palette.silver)
        }
    }
}

struct ChatRow: View {
    let chat: ChatSummary

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Palette.graphite)
                Text(initials)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.emerald)
            }
            .frame(width: 46, height: 46)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))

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
