import SwiftUI

struct LoginView: View {
    enum Mode: Equatable {
        case phone
        case code
        case password
    }

    let mode: Mode

    @EnvironmentObject private var model: AppModel
    @ObservedObject private var ghost = GhostSettings.shared
    @State private var input = ""
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                brandRow

                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(LinearGradient.silver)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.silver)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(3)
                }

                stepIndicator

                VStack(spacing: 14) {
                    field
                    FilledButton(
                        title: buttonTitle,
                        icon: mode == .phone ? Lucide.arrowUp : Lucide.check,
                        enabled: canSubmit,
                        action: submit
                    )
                }

                if let error = model.errorText {
                    HStack(alignment: .top, spacing: 8) {
                        AppIcon(icon: Lucide.info, size: 14, color: Palette.danger, lineWidth: 1.8)
                            .padding(.top, 1)
                        Text(error)
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Palette.danger.opacity(0.08))
                    )
                    .transition(.opacity)
                }



                Text("GHOSTGRAM — сторонний клиент. Не связан с Telegram. Вход выполняется на твоём устройстве, пароль не сохраняется.")
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.silver.opacity(0.6))
                    .lineSpacing(3)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 24)
            .padding(.top, 30)
            .padding(.bottom, 48)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focused = true }
        }
    }

    // MARK: Компоненты

    private var brandRow: some View {
        HStack(spacing: 12) {
            GhostMark(size: 42, active: ghost.masterEnabled)
            VStack(alignment: .leading, spacing: 2) {
                Text("GHOSTGRAM")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(5)
                    .foregroundStyle(Palette.softWhite)
                Text("private client")
                    .font(.system(size: 9, weight: .medium))
                    .tracking(2)
                    .foregroundStyle(Palette.silver)
            }
            Spacer()

        }
    }

    private var stepIndicator: some View {
        HStack(spacing: 6) {
            ForEach(0..<3) { index in
                Capsule()
                    .fill(index <= step ? Palette.emerald : Color.white.opacity(0.10))
                    .frame(height: index == step ? 4 : 2)
                    .frame(maxWidth: .infinity)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: mode)
    }

    private var step: Int {
        switch mode {
        case .phone: return 0
        case .code: return 1
        case .password: return 2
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
            return "Введи номер, на который зарегистрирован аккаунт. Код придёт в Telegram или по SMS."
        case .code:
            return "Введите код, полученный от Telegram. Он действует несколько минут, никому его не передавай."
        case .password:
            return "Включена двухэтапная аутентификация. Пароль передаётся TDLib для проверки Telegram и не сохраняется приложением."
        }
    }

    private var buttonTitle: String {
        switch mode {
        case .phone: return "Получить код"
        case .code: return "Подтвердить"
        case .password: return "Войти"
        }
    }

    private var canSubmit: Bool {
        mode == .password ? !input.isEmpty : input.trimmingCharacters(in: .whitespaces).count >= 4
    }

    private var field: some View {
        Group {
            if mode == .password {
                SecureField("", text: $input, prompt: Text("Пароль").foregroundStyle(Palette.silver.opacity(0.7)))
            } else {
                TextField(
                    "",
                    text: $input,
                    prompt: Text(mode == .phone ? "+7 999 000-00-00" : "00000")
                        .foregroundStyle(Palette.silver.opacity(0.7))
                )
                .keyboardType(mode == .phone ? .phonePad : .numberPad)
                .textContentType(mode == .phone ? .telephoneNumber : .oneTimeCode)
            }
        }
        .focused($focused)
        .font(.system(size: mode == .code ? 28 : 18, weight: .semibold, design: .rounded))
        .tracking(mode == .code ? 8 : 0)
        .foregroundStyle(Palette.softWhite)
        .padding(.horizontal, 20)
        .frame(height: 62)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    focused ? Palette.emerald.opacity(0.5) : Color.white.opacity(0.10),
                    lineWidth: focused ? 1.2 : 0.8
                )
        )
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .submitLabel(.go)
        .onSubmit(submit)
        .animation(.easeInOut(duration: 0.2), value: focused)
    }

    private func submit() {
        Haptics.soft()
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
