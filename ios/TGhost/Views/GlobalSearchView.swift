import SwiftUI

struct GlobalSearchView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var path: [ChatSummary] = []
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Чаты") {
                    ForEach(model.searchResults) { chat in
                        NavigationLink(value: chat) { ChatRow(chat: chat) }
                    }
                }
                Section("Контакты") {
                    ForEach(filteredContacts) { user in
                        Button { model.openContact(user) } label: {
                            HStack {
                                Avatar(title: user.displayName, seed: user.id, photoPath: user.photoPath, size: 36)
                                VStack(alignment: .leading) {
                                    Text(user.displayName).lineLimit(1)
                                    if !user.username.isEmpty { Text("@" + user.username).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                }
                Section("Сообщения") {
                    ForEach(model.messageSearchResults) { message in
                        Button { open(message) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(model.chat(withId: message.chatId)?.title ?? "Чат").font(.caption.weight(.semibold)).lineLimit(1)
                                    Spacer()
                                    Text(message.date, style: .relative).font(.caption2).foregroundStyle(.secondary)
                                }
                                Text(message.text.isEmpty ? "Медиа / сообщение" : message.text).lineLimit(3)
                                if let sender = message.senderName { Text(sender).font(.caption2).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            .overlay { if query.isEmpty { ContentUnavailableView("Глобальный поиск", systemImage: "magnifyingglass", description: Text("Чаты, контакты, сообщения и медиа")) } }
            .navigationTitle("Поиск")
            .searchable(text: $query)
            .navigationDestination(for: ChatSummary.self) { ChatView(chat: $0) }
            .task { model.loadContacts() }
            .onChange(of: query) { _, value in schedule(value) }
            .onChange(of: model.selectedContactChat) { _, chat in if let chat { path.append(chat) } }
            .onDisappear { searchTask?.cancel(); model.clearSearch() }
        }
    }

    private var filteredContacts: [UserProfile] {
        let lowered = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowered.isEmpty else { return [] }
        return model.contacts.filter {
            $0.displayName.lowercased().contains(lowered) || $0.username.lowercased().contains(lowered) || $0.phone.contains(lowered)
        }
    }

    private func schedule(_ value: String) {
        searchTask?.cancel()
        searchTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            model.search(value)
            model.searchAll(value)
        }
    }

    private func open(_ message: MessageItem) {
        guard let chat = model.chat(withId: message.chatId) else { return }
        path.append(chat)
    }
}
