import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Group {
                switch model.stage {
                case .booting:
                    SplashView()
                case .waitPhone:
                    LoginView(mode: .phone).id("phone")
                case .waitCode:
                    LoginView(mode: .code).id("code")
                case .waitPassword:
                    LoginView(mode: .password).id("password")
                case .ready:
                    MainTabsView()
                case .failed(let message):
                    FailureView(message: message)
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { AppBackground() }
        .preferredColorScheme(.dark)
        .tint(Palette.emerald)
        .animation(.easeInOut(duration: 0.34), value: model.stage)
    }
}

// MARK: - Заставка

struct SplashView: View {
    @State private var visible = false

    var body: some View {
        VStack(spacing: 26) {
            GhostMark(size: 116, active: true)
                .scaleEffect(visible ? 1 : 0.82)
                .opacity(visible ? 1 : 0)

            VStack(spacing: 10) {
                Text("GHOSTGRAM")
                    .font(.system(size: 20, weight: .heavy))
                    .tracking(10)
                    .foregroundStyle(LinearGradient.silver)

                Text("независимый Telegram-клиент")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(2.4)
                    .foregroundStyle(Palette.silver.opacity(0.85))
            }
            .opacity(visible ? 1 : 0)
            .offset(y: visible ? 0 : 8)

            ProgressView()
                .tint(Palette.emerald)
                .scaleEffect(0.8)
                .opacity(visible ? 1 : 0)
                .padding(.top, 8)
        }
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.8).delay(0.05)) {
                visible = true
            }
        }
    }
}

// MARK: - Ошибка

struct FailureView: View {
    let message: String
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 16) {
            GhostMark(size: 76, active: false)
            Text("Соединение потеряно")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Palette.softWhite)
            Text(message)
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.silver)
                .padding(.horizontal, 40)
            Text("Закрой приложение и открой заново.")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.emerald.opacity(0.8))
                .padding(.top, 4)
        }
        .opacity(appeared ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.4)) { appeared = true } }
    }
}

