import SwiftUI

struct PrivacySettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                Text("Изменения применяются непосредственно к настройкам конфиденциальности Telegram. Составные правила (исключения по людям/группам) показываются как «Индивидуально»; выбор простого уровня заменит их.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            ForEach(PrivacySettingsCatalog.all) { setting in
                Picker(setting.title, selection: Binding(
                    get: { model.privacyLevels[setting.key] ?? .custom },
                    set: { model.setPrivacy(settingType: setting.type, key: setting.key, level: $0) }
                )) {
                    ForEach(PrivacyLevel.allCases.filter { $0 != .custom }) { level in
                        Text(level.title).tag(level)
                    }
                    if model.privacyLevels[setting.key] == .custom { Text(PrivacyLevel.custom.title).tag(PrivacyLevel.custom) }
                }
            }
        }
        .navigationTitle("Конфиденциальность")
        .task { model.loadPrivacySettings() }
        .refreshable { model.loadPrivacySettings() }
    }
}

struct NotificationsSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            ForEach(model.chats) { chat in
                Toggle(isOn: Binding(
                    get: { !chat.isMuted },
                    set: { model.setChatMuted(chat.id, muted: !$0) }
                )) {
                    VStack(alignment: .leading) {
                        Text(chat.title).lineLimit(1)
                        Text(chat.kind.label).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Уведомления")
        .task { model.loadChats() }
    }
}

struct BlockedUsersView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            ForEach(model.blockedUsers) { user in
                HStack {
                    Avatar(title: user.displayName, seed: user.id, photoPath: user.photoPath, size: 40)
                    VStack(alignment: .leading) {
                        Text(user.displayName)
                        if !user.username.isEmpty { Text("@" + user.username).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button("Разблокировать") { model.setBlocked(userId: user.id, blocked: false) }
                        .buttonStyle(.borderless)
                }
            }
            if model.blockedUsers.isEmpty { ContentUnavailableView("Нет заблокированных", systemImage: "person.crop.circle.badge.xmark") }
        }
        .navigationTitle("Заблокированные")
        .task { model.loadBlockedUsers() }
        .refreshable { model.loadBlockedUsers() }
    }
}

struct AppearanceSettingsView: View {
    @AppStorage("appAppearance") private var appearance = "system"
    @AppStorage("appLanguage") private var language = "system"
    @AppStorage("appDynamicTypeSize") private var dynamicTypeSize = "large"
    @AppStorage("appReduceMotion") private var reduceMotion = false

    var body: some View {
        Form {
            Section("Оформление") {
                Picker("Тема", selection: $appearance) {
                    Text("Как в системе").tag("system")
                    Text("Тёмная").tag("dark")
                    Text("Светлая").tag("light")
                }
                .pickerStyle(.segmented)
                Picker("Язык", selection: $language) {
                    Text("Как в системе").tag("system")
                    Text("Русский").tag("ru")
                    Text("English").tag("en")
                }
                Picker("Размер текста", selection: $dynamicTypeSize) {
                    Text("XS").tag("xSmall")
                    Text("S").tag("small")
                    Text("M").tag("medium")
                    Text("L").tag("large")
                    Text("XL").tag("xLarge")
                    Text("XXL").tag("xxLarge")
                    Text("XXXL").tag("xxxLarge")
                    Text("A1").tag("accessibility1")
                    Text("A2").tag("accessibility2")
                    Text("A3").tag("accessibility3")
                    Text("A4").tag("accessibility4")
                    Text("A5").tag("accessibility5")
                }
                Toggle("Меньше анимации", isOn: $reduceMotion)
            }
        }
        .navigationTitle("Оформление и доступность")
    }
}

struct StorageSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var preferences = GhostSettings.shared
    @State private var confirmOptimize = false
    @State private var confirmClearCache = false
    @State private var confirmClearDrafts = false
    @State private var storageText = "Не загружено"
    @State private var loading = false

    var body: some View {
        Form {
            Section("Автозагрузка") {
                Toggle("Загружать медиа автоматически", isOn: $preferences.autoDownloadMedia)
                Text("Стикеры и фото в открытом чате; большие видео/документы/голосовые можно загрузить вручную.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Хранилище") {
                LabeledContent("Статистика", value: storageText)
                Button("Обновить") { refreshStorage() }
                Button("Оптимизировать занимаемое место") { confirmOptimize = true }
                Button("Очистить неиспользуемый кэш") { confirmClearCache = true }
                Button("Удалить локальные черновики") { confirmClearDrafts = true }
            }
            Section("Ограничения") {
                Text("Не удаляются сообщения на сервере Telegram. Оптимизация затрагивает только локальный кэш TDLib. Отдельные лимиты кэша, сроки хранения и полный список занимаемых файлов здесь пока не настраиваются.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Данные и память")
        .task { refreshStorage() }
        .confirmationDialog("Оптимизировать локальный кэш?", isPresented: $confirmOptimize) { Button("Оптимизировать") { model.optimizeStorage(); refreshStorage() } }
        .confirmationDialog("Очистить локальный кэш?", isPresented: $confirmClearCache, titleVisibility: .visible) { Button("Очистить", role: .destructive) { model.optimizeStorage(forceClearCache: true); refreshStorage() } }
        .confirmationDialog("Удалить только локальные черновики?", isPresented: $confirmClearDrafts, titleVisibility: .visible) { Button("Удалить", role: .destructive) { model.clearDrafts() } }
    }

    private func refreshStorage() {
        loading = true
        Task { @MainActor in
            let value = await model.storageStatisticsSummary()
            storageText = value.isEmpty ? "Недоступно" : value
            loading = false
        }
    }
}
