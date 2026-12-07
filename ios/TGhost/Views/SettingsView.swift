import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmLogout = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $model.ghostMode) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ghost-режим")
                            Text("Читать без отметки «прочитано»")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.silver)
                        }
                    }
                    .tint(Palette.emerald)

                    Toggle(isOn: $model.hideOnline) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Скрывать онлайн")
                            Text("Статус «был(а) недавно» вместо зелёной точки")
                                .font(.system(size: 11))
                                .foregroundStyle(Palette.silver)
                        }
                    }
                    .tint(Palette.emerald)
                } header: {
                    Text("Приватность")
                }
                .onChange(of: model.ghostMode) { _, _ in model.applyGhostSettings() }
                .onChange(of: model.hideOnline) { _, _ in model.applyGhostSettings() }

                Section("Подключение") {
                    LabeledContent("Устройство", value: "\(model.deviceModel) / \(model.systemVersion)")
                    LabeledContent("Клиент", value: model.appVersion)
                    LabeledContent("Аккаунт", value: model.myName.isEmpty ? "—" : model.myName)
                    LabeledContent("Протокол", value: "TDLib · JSON")
                }

                Section {
                    Button(role: .destructive) {
                        confirmLogout = true
                    } label: {
                        Text("Выйти из аккаунта")
                    }
                } footer: {
                    Text("TGhost — сторонний клиент. Не связан с Telegram. Учётные данные не передаются третьим лицам.")
                        .font(.system(size: 11))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.obsidian)
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
            .confirmationDialog("Выйти из аккаунта?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Выйти", role: .destructive) {
                    model.logout()
                    dismiss()
                }
                Button("Отмена", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }
}
