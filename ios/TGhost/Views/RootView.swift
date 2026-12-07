import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            Palette.obsidian.ignoresSafeArea()

            switch model.stage {
            case .booting:
                SplashView()
            case .waitPhone:
                LoginView(mode: .phone)
            case .waitCode:
                LoginView(mode: .code)
            case .waitPassword:
                LoginView(mode: .password)
            case .ready:
                ChatListView()
            case .failed(let message):
                FailureView(message: message)
            }
        }
        .preferredColorScheme(.dark)
        .tint(Palette.emerald)
    }
}

struct SplashView: View {
    @State private var visible = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "eye.slash.fill")
                .font(.system(size: 46, weight: .semibold))
                .foregroundStyle(Palette.emerald)
                .shadow(color: Palette.emerald.opacity(0.4), radius: 26)
                .scaleEffect(visible ? 1 : 0.85)
                .opacity(visible ? 1 : 0)

            Text("TGHOST")
                .font(.system(size: 13, weight: .bold))
                .tracking(8)
                .foregroundStyle(Palette.softWhite)

            Text("ghost client · unofficial")
                .font(.system(size: 10))
                .tracking(1.4)
                .foregroundStyle(Palette.silver)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.6)) { visible = true }
        }
    }
}

struct FailureView: View {
    let message: String
    @EnvironmentObject private var model: AppModel
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32))
                .foregroundStyle(Palette.silver)
            Text("Не удалось подключиться")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.softWhite)
            Text(message)
                .font(.system(size: 12))
                .multilineTextAlignment(.center)
                .foregroundStyle(Palette.silver)
                .padding(.horizontal, 34)
        }
        .opacity(appeared ? 1 : 0)
        .onAppear { withAnimation { appeared = true } }
    }
}
