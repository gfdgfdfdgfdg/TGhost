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
    @ObservedObject private var preferences = GhostSettings.shared
    @State private var confirmClear = false

    var body: some View {
        List {
            Section("Ghost Mode") {
                Toggle("Включить Ghost", isOn: ghostBinding(\.masterEnabled))
                if preferences.masterEnabled {
                    Toggle("Не отмечать сообщения прочитанными", isOn: ghostBinding(\.hideReadReceipts))
                    Toggle("Скрыть мой онлайн", isOn: ghostBinding(\.hideOnline))
                    Toggle("Не отправлять «печатает…»", isOn: ghostBinding(\.hideTyping))
                    Toggle("Хранить удалённые сообщения локально", isOn: ghostBinding(\.keepDeleted))
                }
                LabeledContent("Активные функции", value: "\(preferences.activeFeatureCount)")
            }
            Section("Ограничения") {
                Text("Работают только штатные возможности приложения. Не обходятся protected content, self-destruct, secret chats, серверные права и настройки приватности собеседника. Хранение удалённых сообщений работает только для уже полученного контента с `can_be_saved`, не для защищённых и секретных чатов.")
                Text("Не реализованы: запись звонков в галерею, скрытие уведомлений, полностью анонимный режим, AyuGram anti-recall за пределами локально полученных сообщений, отметки внешним наблюдателям.")
            }
            Section("Локальные данные") {
                LabeledContent("Сохранённых удалённых", value: "\(model.deletedCount)")
                Button("Очистить сохранённые удалённые", role: .destructive) { confirmClear = true }
                    .disabled(model.deletedCount == 0)
            }
        }
        .navigationTitle("Ghost")
        .confirmationDialog("Удалить локальный архив без возможности восстановления?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Удалить архив", role: .destructive) { model.clearDeletedArchive() }
        }
    }

    private func ghostBinding(_ keyPath: ReferenceWritableKeyPath<GhostSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { preferences[keyPath: keyPath] },
            set: { preferences[keyPath: keyPath] = $0; model.applyGhostSettings() }
        )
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
