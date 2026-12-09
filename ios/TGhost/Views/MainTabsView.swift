import SwiftUI

struct MainTabsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        TabView {
            ChatListView()
                .tabItem { Label("Чаты", systemImage: "bubble.left.and.bubble.right") }
                .badge(model.chats.reduce(0) { $0 + $1.unreadCount })
            ContactsView()
                .tabItem { Label("Контакты", systemImage: "person.2") }
            NavigationStack { GhostCenterView() }
                .tabItem { Label("Ghost", systemImage: "lock.shield") }
            SettingsView()
                .tabItem { Label("Настройки", systemImage: "gearshape") }
        }
        .tint(Palette.emerald)
        .alert("GHOSTGRAM", isPresented: Binding(
            get: { model.errorText != nil || model.notice != nil },
            set: { if !$0 { model.errorText = nil; model.notice = nil } }
        )) {
            Button("OK") { model.errorText = nil; model.notice = nil }
        } message: { Text(model.errorText ?? model.notice ?? "") }
    }
}

struct GhostCenterView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirmClear = false
    var body: some View {
        List {
            Section("Локальные данные") {
                Text("Зашифрованный архив собственных данных ещё не реализован. Новые удалённые сообщения не сохраняются.")
                Button("Очистить архив прежней версии", role: .destructive) { confirmClear = true }
            }
            Section("Приватность Telegram") {
                Text("GHOSTGRAM сохраняет штатные статусы прочтения, активности и набора текста. Ограничения на сохранение и удаление контента соблюдаются.")
            }
        }
        .navigationTitle("Ghost")
        .confirmationDialog("Удалить прежний локальный архив без возможности восстановления?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Удалить архив", role: .destructive) { model.clearDeletedArchive() }
        }
    }
}

struct ContactsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var path: [ChatSummary] = []
    @State private var addingContact = false
    @State private var profileUserId: Int64?

    var body: some View {
        NavigationStack(path: $path) {
            List(model.contacts) { user in
                Button { model.openContact(user) } label: {
                    HStack {
                        Avatar(title: user.displayName, seed: user.id, photoPath: user.photoPath, size: 44)
                        VStack(alignment: .leading) {
                            Text(user.displayName).foregroundStyle(Palette.softWhite)
                            if !user.username.isEmpty { Text("@" + user.username).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                .contextMenu {
                    Button("Профиль", systemImage: "person.crop.circle") { profileUserId = user.id }
                    Button("Написать", systemImage: "message") { model.openContact(user) }
                }
            }
            .overlay {
                if model.contacts.isEmpty {
                    if model.contactsLoaded {
                        ContentUnavailableView("Нет контактов", systemImage: "person.2", description: Text("Добавьте контакт или найдите пользователя Telegram."))
                    } else { ProgressView("Загрузка контактов…") }
                }
            }
            .navigationTitle("Контакты")
            .navigationDestination(for: ChatSummary.self) { ChatView(chat: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addingContact = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Добавить контакт")
                }
            }
            .sheet(isPresented: $addingContact) { AddContactView().environmentObject(model) }
            .sheet(isPresented: Binding(get: { profileUserId != nil }, set: { if !$0 { profileUserId = nil } })) {
                if let profileUserId { ProfileView(userId: profileUserId).environmentObject(model) }
            }
            .task { model.loadContacts() }
            .refreshable { model.loadContacts() }
            .onChange(of: model.selectedContactChat) { _, chat in
                if let chat { path.append(chat) }
            }
        }
    }
}
