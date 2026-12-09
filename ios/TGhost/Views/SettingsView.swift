import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var preferences = GhostSettings.shared
    @State private var confirmLogout = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Мой аккаунт") {
                    if let photoPath = model.profile.photoPath { LocalImage(path: photoPath, contentMode: .fill).frame(width: 48, height: 48).clipShape(Circle()) }
                    LabeledContent("Имя", value: model.profile.displayName)
                    if !model.profile.username.isEmpty { LabeledContent("Username", value: "@" + model.profile.username) }
                    NavigationLink("Мой профиль") { ProfileView(userId: model.myUserId, isOwn: true).environmentObject(model) }
                    NavigationLink("Активные сессии") { SessionsView() }
                }
                Section("Конфиденциальность") {
                    NavigationLink("Настройки конфиденциальности") { PrivacySettingsView().environmentObject(model) }
                    NavigationLink("Заблокированные пользователи") { BlockedUsersView().environmentObject(model) }
                }
                Section("Контакты") { NavigationLink("Контакты") { ContactsView().environmentObject(model) } }
                Section("Уведомления и звуки") {
                    NavigationLink("Уведомления по чатам") { NotificationsSettingsView().environmentObject(model) }
                }
                Section("Данные и память") {
                    Toggle("Загружать медиа автоматически", isOn: $preferences.autoDownloadMedia)
                    NavigationLink("Данные и память / очистка кэша") { StorageSettingsView().environmentObject(model) }
                }
                Section("Папки") { NavigationLink("Папки с чатами") { ChatFoldersView().environmentObject(model) } }
                Section("Оформление") {
                    NavigationLink("Оформление") { AppearanceSettingsView() }
                }
                Section("Язык") {
                    NavigationLink("Язык") { AppearanceSettingsView() }
                }
                Section("Звонки") { NavigationLink("Недавние звонки") { RecentCallsView().environmentObject(model) } }
                Section("Telegram") {
                    NavigationLink("Мои звезды") { MyStarsView().environmentObject(model) }
                    NavigationLink("Telegram Premium") { PremiumView().environmentObject(model) }
                    NavigationLink("Отправить подарок") { GiftView().environmentObject(model) }
                }
                Section("Диагностика") {
                    LabeledContent("Клиент", value: model.appVersion)
                    LabeledContent("Подключение", value: model.connectionText)
                    LabeledContent("iOS", value: model.systemVersion)
                    LabeledContent("TDLib", value: model.libraryVersion)
                    LabeledContent("Сборка", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                    Text("Экспериментальная версия. Мультиаккаунтность, звонки, Stories и push-уведомления пока не реализованы в этой рабочей копии.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("О приложении") {
                    NavigationLink("Лицензии компонентов") {
                        ScrollView {
                            Text(Self.licenses).font(.footnote).textSelection(.enabled).padding()
                        }.navigationTitle("Лицензии")
                    }
                }
                Section {
                    Button("Выйти из аккаунта", role: .destructive) { confirmLogout = true }
                } footer: {
                    Text("GHOSTGRAM — независимый клиент, использующий Telegram API. Не является официальным приложением Telegram.")
                }
            }
            .navigationTitle("Настройки")
            .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Выйти", role: .destructive) { model.logout() }
            }
        }
    }
    private static var licenses: String {
        guard let url = Bundle.main.url(forResource: "ThirdPartyLicenses", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "Лицензии недоступны" }
        return text
    }
}

struct SessionsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var terminating: TelegramSession?
    var body: some View {
        List(model.sessions) { session in
            VStack(alignment: .leading, spacing: 6) {
                Text(session.device).font(.headline)
                Text(session.application).font(.subheadline)
                if session.isCurrent { Text("Текущая сессия").foregroundStyle(Palette.emerald) }
                Text(session.lastActive, style: .relative).font(.caption).foregroundStyle(.secondary)
                if !session.isCurrent {
                    Button("Завершить сессию", role: .destructive) { terminating = session }
                }
            }
        }
        .overlay { if !model.sessionsLoaded { ProgressView() } }
        .navigationTitle("Активные сессии")
        .task { model.loadSessions() }
        .refreshable { model.loadSessions() }
        .confirmationDialog("Завершить выбранную сессию?", isPresented: Binding(get: { terminating != nil }, set: { if !$0 { terminating = nil } }), titleVisibility: .visible) {
            if let session = terminating {
                Button("Завершить", role: .destructive) { model.terminateSession(session.id); terminating = nil }
            }
        }
    }
}
