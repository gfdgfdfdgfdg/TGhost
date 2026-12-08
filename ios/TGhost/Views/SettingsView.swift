import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var preferences = GhostSettings.shared
    @State private var confirmLogout = false
    var body: some View {
        NavigationStack {
            Form {
                Section("Мой аккаунт") {
                    LabeledContent("Имя", value: model.profile.displayName)
                    if !model.profile.username.isEmpty { LabeledContent("Username", value: "@" + model.profile.username) }
                    NavigationLink("Активные сессии") { SessionsView() }
                }
                Section("Данные") {
                    Toggle("Загружать фотографии автоматически", isOn: $preferences.autoDownloadMedia)
                }
                Section("Диагностика") {
                    LabeledContent("Клиент", value: model.appVersion)
                    LabeledContent("Подключение", value: model.connectionText)
                    LabeledContent("iOS", value: model.systemVersion)
                    LabeledContent("TDLib (зависимость)", value: "1.8.71-96f502d3")
                    LabeledContent("Сборка", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—")
                    Text("Экспериментальная версия. Мультиаккаунтность, звонки, Stories и push-уведомления пока не реализованы в этой рабочей копии.")
                        .font(.footnote).foregroundStyle(.secondary)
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
