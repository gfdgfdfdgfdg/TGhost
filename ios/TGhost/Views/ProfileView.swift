import SwiftUI
import PhotosUI

struct ProfileView: View {
    let userId: Int64
    var isOwn: Bool = false

    @EnvironmentObject private var model: AppModel
    @State private var editing = false

    var body: some View {
        Group {
            if let user = model.viewedProfile, user.id == userId {
                profileContent(user)
            } else if model.viewedProfileLoading {
                ProgressView("Загрузка профиля…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = model.viewedProfileError {
                ContentUnavailableView("Не удалось открыть профиль", systemImage: "person.crop.circle.badge.exclamationmark", description: Text(error))
            } else {
                ProgressView()
            }
        }
        .navigationTitle(isOwn ? "Мой профиль" : "Профиль")
        .navigationBarTitleDisplayMode(.inline)
        .task { model.openUserProfile(userId) }
        .sheet(isPresented: $editing) {
            if let user = model.viewedProfile { OwnProfileEditView(user: user).environmentObject(model) }
        }
    }

    private func profileContent(_ user: UserProfile) -> some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    Avatar(title: user.displayName, seed: user.id, photoPath: user.photoPath, size: 72)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 5) {
                            Text(user.displayName).font(.headline)
                            if user.isVerified { Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.emerald) }
                            if user.isPremium { Image(systemName: "star.fill").foregroundStyle(Palette.emerald) }
                        }
                        if !user.username.isEmpty { Text("@" + user.username).foregroundStyle(.secondary) }
                        if !user.phone.isEmpty { Text(user.phone).font(.caption).foregroundStyle(.secondary) }
                HStack(spacing: 6) {
                    Text("ID").foregroundStyle(.secondary)
                    Text(String(user.id)).textSelection(.enabled)
                    Button { UIPasteboard.general.string = String(user.id) } label: { Image(systemName: "doc.on.doc") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Копировать ID пользователя")
                }
                .font(.caption)
                    }
                }
                if !user.bio.isEmpty { Text(user.bio).textSelection(.enabled) }
            }

            Section("Информация") {
                if user.isContact { Label("Контакт", systemImage: "person.crop.circle.badge.checkmark") }
                if user.isMutualContact { Label("Взаимный контакт", systemImage: "person.2") }
                if user.commonChatCount > 0 { LabeledContent("Общие группы", value: "\(user.commonChatCount)") }
                if user.supportsVideoCalls { LabeledContent("Видеозвонки Telegram", value: "Поддерживаются аккаунтом") }
                if user.canBeCalled { LabeledContent("Звонки Telegram", value: "Разрешены аккаунтом") }
            }

            Section {
                Button("Написать") { model.openPrivateChatWithUser(user.id) }
                if isOwn {
                    Button("Редактировать профиль") { editing = true }
                } else {
                    if !user.isContact {
                        Button("Добавить в контакты") {
                            model.addExistingContact(
                                userId: user.id,
                                phone: user.phone,
                                firstName: user.displayName,
                                lastName: "",
                                sharePhoneNumber: false
                            )
                        }
                    }
                    Button(user.isBlocked ? "Разблокировать" : "Заблокировать", role: user.isBlocked ? nil : .destructive) {
                        model.setBlocked(userId: user.id, blocked: !user.isBlocked)
                    }
                }
            }
        }
    }
}

struct RecentCallsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List(model.recentCalls) { call in
            HStack {
                Image(systemName: call.isOutgoing ? "phone.arrow.up.right" : "phone.arrow.down.left")
                VStack(alignment: .leading) {
                    Text(call.senderName ?? model.chat(withId: call.chatId)?.title ?? "Звонок")
                    Text(call.date, style: .relative).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: call.isOutgoing ? "phone.arrow.up.right" : "phone.arrow.down.left").opacity(0)
            }
        }
        .overlay { if model.recentCalls.isEmpty { ContentUnavailableView("Недавние звонки", systemImage: "phone", description: Text("Звонки в этой сборке недоступны; записей нет.")) } }
        .navigationTitle("Недавние звонки")
    }
}

struct PremiumView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section("Текущий аккаунт") { LabeledContent("Telegram Premium", value: model.profile.isPremium ? "Активен" : "Не активен") }
            Section("Доступность") {
                Text("Просмотр статуса Premium подключён. Покупка/продление Premium, подарки за Stars, App Store/Telegram payment flow и Premium-only features не реализованы и не имитируются.")
                Text("Доступность конкретных Premium-функций должна проверяться сервером Telegram для каждого действия.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Telegram Premium")
    }
}

struct GiftView: View {
    @EnvironmentObject private var model: AppModel
    @State private var recipientQuery = ""

    var body: some View {
        Form {
            Section("Подарок") {
                TextField("Получатель", text: $recipientQuery)
                Text("Отправка подарков не реализована. Приложение не создаёт платежи и не тратит Stars.")
            }
        }
        .navigationTitle("Отправить подарок")
    }
}

struct MyStarsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section {
                if model.starsLoaded { LabeledContent("Telegram Stars", value: "\(model.starCount)") }
                else { ProgressView("Загрузка баланса…") }
            }
            Section("Возможности") { Text("Покупка Stars, трата Stars, подарки и полная история транзакций пока не реализованы.") }
        }
        .navigationTitle("Мои звезды")
        .task { model.loadMyStars() }
        .refreshable { model.loadMyStars() }
    }
}

struct ChatFoldersView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        List {
            ForEach(model.chatFolders) { folder in
                VStack(alignment: .leading, spacing: 4) {
                    Label(folder.title, systemImage: "folder").font(.headline)
                    Text("Закреплено \(folder.pinnedChatCount) · Включено \(folder.includedChatCount) · Исключено \(folder.excludedChatCount)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if model.chatFolders.isEmpty { ContentUnavailableView("Нет папок", systemImage: "folder", description: Text("Папки Telegram ещё не получены или не созданы.")) }
        }
        .navigationTitle("Папки с чатами")
    }
}

struct ChatSearchView: View {
    let chat: ChatSummary
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var task: Task<Void, Never>?

    var body: some View {
        List(model.inChatSearchResults) { message in
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(message.senderName ?? (message.isOutgoing ? "Вы" : chat.title)).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Text(message.date, style: .relative).font(.caption2).foregroundStyle(.secondary)
                }
                Text(message.text.isEmpty ? "Медиа / сообщение" : message.text).lineLimit(5)
            }
        }
        .navigationTitle("Поиск в переписке")
        .searchable(text: $query)
        .onChange(of: query) { _, value in
            task?.cancel()
            task = Task { @MainActor in
                try? await Task.sleep(nanoseconds: 280_000_000)
                guard !Task.isCancelled else { return }
                model.searchInChat(chatId: chat.id, query: value)
            }
        }
        .onDisappear { task?.cancel() }
    }
}

struct ReportView: View {
    let chat: ChatSummary
    let messageIds: [Int64]
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                if model.reportComplete {
                    Label("Жалоба отправлена", systemImage: "checkmark.circle").foregroundStyle(Palette.emerald)
                    Button("Готово") { dismiss() }
                } else if model.reportNeedsMessages {
                    Section("Выберите сообщения") {
                        Text("Сервер запросил сообщения. Откройте жалобу из контекстного меню сообщения; отправка жалобы на чат без сообщений невозможна.")
                        Button("Назад") { model.reportChat(chat.id) }
                    }
                } else if model.reportNeedsText {
                    Section("Дополнительно") {
                        TextField("Детали", text: $text, axis: .vertical).lineLimit(3...8)
                        Button("Отправить") {
                            let id = model.reportOptionId
                            model.reportChat(chat.id, optionId: id, messageIds: messageIds, text: text)
                        }
                        if model.reportTextOptional {
                            Button("Пропустить") {
                                let id = model.reportOptionId
                                model.reportChat(chat.id, optionId: id, messageIds: messageIds)
                            }
                        }
                    }
                } else if !model.reportOptions.isEmpty {
                    Section(model.reportTitle.isEmpty ? "Причина" : model.reportTitle) {
                        ForEach(model.reportOptions) { option in
                            Button(option.text) { model.reportChat(chat.id, optionId: option.id, messageIds: messageIds) }
                        }
                    }
                } else { ProgressView() }
            }
            .navigationTitle("Жалоба")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
        }
    }
}

struct ChatInfoView: View {
    let chat: ChatSummary
    @EnvironmentObject private var model: AppModel
    @State private var reporting = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Avatar(title: chat.title, seed: chat.id, photoPath: chat.photoPath, size: 64)
                        VStack(alignment: .leading) {
                            Text(chat.title).font(.headline)
                            Text(chat.kind.label).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Основное") {
                    LabeledContent("Название", value: chat.title)
                    HStack {
                        Text("ID").foregroundStyle(.secondary)
                        Text(String(chat.id)).textSelection(.enabled)
                        Button { UIPasteboard.general.string = String(chat.id) } label: { Image(systemName: "doc.on.doc") }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Копировать ID чата")
                    }
                    LabeledContent("Тип", value: chat.kind.label)
                    LabeledContent("Непрочитанные", value: "\(chat.unreadCount)")
                    LabeledContent("Закреплён", value: chat.isPinned ? "Да" : "Нет")
                    LabeledContent("Уведомления", value: chat.isMuted ? "Отключены" : "Включены")
                }
                Section("Действия") {
                    Button(chat.isMuted ? "Включить уведомления" : "Отключить уведомления") { model.setChatMuted(chat.id, muted: !chat.isMuted) }
                    Button(chat.isPinned ? "Открепить" : "Закрепить") { model.setChatPinned(chat.id, pinned: !chat.isPinned) }
                    NavigationLink("Поиск в переписке") { ChatSearchView(chat: chat).environmentObject(model) }
                    Button("Жалоба", role: .destructive) { reporting = true; model.reportChat(chat.id) }
                }
            }
            .navigationTitle("Информация")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $reporting) { ReportView(chat: chat, messageIds: []).environmentObject(model) }
        }
    }
}

struct OwnProfileEditView: View {
    let user: UserProfile
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var firstName = ""
    @State private var lastName = ""
    @State private var username = ""
    @State private var bio = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoLoading = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Имя") {
                    TextField("Имя", text: $firstName)
                    TextField("Фамилия", text: $lastName)
                }
                Section("О себе") {
                    TextField("Username без @", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Bio", text: $bio, axis: .vertical).lineLimit(2...5)
                }
                Section("Фото профиля") {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("Выбрать фото", systemImage: "photo")
                    }
                    .disabled(photoLoading)
                }
            }
            .navigationTitle("Редактировать")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        model.updateOwnProfile(firstName: firstName, lastName: lastName, username: username, bio: bio)
                        dismiss()
                    }
                    .disabled(firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                firstName = user.firstName
                lastName = user.lastName
                username = user.username
                bio = user.bio
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                photoLoading = true
                Task { @MainActor in
                    defer { photoLoading = false; selectedPhoto = nil }
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let image = UIImage(data: data),
                          let jpeg = image.jpegData(compressionQuality: 0.9) else {
                        model.errorText = "Не удалось прочитать фото профиля"
                        return
                    }
                    model.setProfilePhoto(jpeg)
                }
            }
        }
    }
}

struct AddContactView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var firstName = ""
    @State private var lastName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Новый контакт") {
                    TextField("Номер телефона", text: $phone)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                    TextField("Имя", text: $firstName)
                    TextField("Фамилия", text: $lastName)
                }
            }
            .navigationTitle("Добавить контакт")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Добавить") {
                        model.importContact(phone: phone, firstName: firstName, lastName: lastName)
                        dismiss()
                    }
                    .disabled(phone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || firstName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
