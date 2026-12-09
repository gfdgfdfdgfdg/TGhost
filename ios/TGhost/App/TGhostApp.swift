import SwiftUI

@main
struct TGhostApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("appAppearance") private var appAppearance = "system"
    @AppStorage("appLanguage") private var appLanguage = "system"
    @AppStorage("appDynamicTypeSize") private var appDynamicTypeSize = "large"
    @AppStorage("appReduceMotion") private var appReduceMotion = false

    var body: some Scene {
        let locale = appLanguage == "system" ? Locale.autoupdatingCurrent : Locale(identifier: appLanguage)
        let colorScheme: ColorScheme? = appAppearance == "dark" ? .dark : appAppearance == "light" ? .light : nil
        let dynamicTypeSize: DynamicTypeSize
        switch appDynamicTypeSize {
        case "xSmall": dynamicTypeSize = .xSmall
        case "small": dynamicTypeSize = .small
        case "medium": dynamicTypeSize = .medium
        case "xLarge": dynamicTypeSize = .xLarge
        case "xxLarge": dynamicTypeSize = .xxLarge
        case "xxxLarge": dynamicTypeSize = .xxxLarge
        case "accessibility1": dynamicTypeSize = .accessibility1
        case "accessibility2": dynamicTypeSize = .accessibility2
        case "accessibility3": dynamicTypeSize = .accessibility3
        case "accessibility4": dynamicTypeSize = .accessibility4
        case "accessibility5": dynamicTypeSize = .accessibility5
        default: dynamicTypeSize = .large
        }

        return WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.locale, locale)
                .preferredColorScheme(colorScheme)
                .dynamicTypeSize(dynamicTypeSize)
                .transaction { transaction in
                    if appReduceMotion { transaction.animation = nil }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            model.setApplicationActive(phase == .active)
        }
    }
}
