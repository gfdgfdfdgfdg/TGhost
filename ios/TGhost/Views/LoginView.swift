import SwiftUI

struct LoginView: View {
    enum Mode: Equatable {
        case phone
        case code
        case password
    }

    let mode: Mode

    @EnvironmentObject private var model: AppModel
    @State private var input = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header

                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Palette.softWhite)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.silver)
                        .fixedSize(horizontal: false, vertical: true)
                }

                field

                Button(action: submit) {
                    HStack {
                        Text(buttonTitle)
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Image(systemName: "arrow.right")
                            .font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(Palette.obsidian)
                    .padding(.horizontal, 20)
                    .frame(height: 52)
                    .background(Capsule().fill(Palette.emerald))
                }
                .buttonStyle(PrimaryAction())
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)

                if let error = model.errorText {
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(hex: "FF7A7A"))
                }

                ghostNote
            }
            .padding(.horizontal, 26)
            .padding(.top, 44)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear { focused = true }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.slash.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Palette.emerald)
            Text("TGHOST")
                .font(.system(size: 12, weight: .bold))
                .tracking(6)
                .foregroundStyle(Palette.softWhite)
            Spacer()
            GhostBadge(active: model.ghostMode)
        }
    }

    private var title: String {
        switch mode {
        case .phone: return "Вход в Telegram"
        case .code: return "Код из Telegram"
        case .password: return "Облачный пароль"
        }
    }

    private var subtitle: String {
        switch mode {
        case .phone:
            return "Номер используется только для входа в твой аккаунт. Клиент сторонний, не связан с Telegram."
        case .code:
            return "Код пришёл в приложение Telegram или SMS. Введи его здесь."
        case .password:
            return "Включена двухэтапная аутентификация. Введи пароль, он не сохраняется."
        }
    }

    private var buttonTitle: String {
        switch mode {
        case .phone: return "Получить код"
        case .code: return "Подтвердить"
        case .password: return "Войти"
        }
    }

    private var field: some View {
        Group {
            if mode == .password {
                SecureField("Пароль", text: $input)
            } else {
                TextField(mode == .phone ? "+7 999 000-00-00" : "12345", text: $input)
                    .keyboardType(mode == .phone ? .phonePad : .numberPad)
                    .textContentType(mode == .phone ? .telephoneNumber : .oneTimeCode)
            }
        }
        .focused($focused)
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(Palette.softWhite)
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8)
        )
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .submitLabel(.go)
        .onSubmit(submit)
    }

    private var ghostNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Ghost-режим включён", systemImage: "eye.slash")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Palette.emerald)
            Text("Просмотр без отметки «прочитано», статус «был(а) недавно». Устройство в активных сессиях: \(model.deviceModel) / \(model.systemVersion).")
                .font(.system(size: 11))
                .foregroundStyle(Palette.silver)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Palette.graphite)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Palette.emerald.opacity(0.22), lineWidth: 0.8)
        )
        .padding(.top, 6)
    }

    private func submit() {
        switch mode {
        case .phone:
            model.requestCode(phone: input)
        case .code:
            model.submitCode(input)
        case .password:
            model.submitPassword(input)
        }
        input = ""
        focused = true
    }
}
