"""Build the pinned EyeGram client as an isolated unsigned candidate."""
import json, os, pathlib, re, subprocess, sys
root = pathlib.Path(__file__).resolve().parents[2]
source = root / "upstream/Telegram-iOS"
report = json.loads((root / "migration/telegram-ios/report.json").read_text())
if report["blockers"]:
    raise SystemExit("Preflight failed; refusing expensive build")
env = dict(os.environ, DEVELOPER_DIR=report["developer_dir"])
# The upstream single checksum is for arm64. Pin the official Intel release digest,
# verified from bazelbuild/bazel release 8.4.2 asset metadata; never disable verification.
import platform
if platform.machine() == "x86_64":
    versions_path = source / "versions.json"
    versions = json.loads(versions_path.read_text())
    assert versions["bazel"].split(":")[0] == "9.2.0"
    versions["bazel"] = "9.2.0:14c9bcb01303b38192e0e2895051c1bcf19bf89d7e416f5aeeeb48b6b624cfbf"
    versions_path.write_text(json.dumps(versions, indent=2))

    # Upstream pins WASI SDK for Apple Silicon; this supported runner is Intel macOS.
    # Keep URL, version, sandbox and SHA-256 verification; select the matching verified release.
    module_path = source / "MODULE.bazel"
    module_text = module_path.read_text()
    replacements = [
        ("wasi-sdk-33.0-arm64-macos.tar.gz", "wasi-sdk-33.0-x86_64-macos.tar.gz"),
        ('sha256 = "85c997a2665ead91673b5bb88b7d0df3fc8900df3bfa244f720d478187bbdc78"',
         'sha256 = "18f3f201ba9734e6a4455b0b6410690395a55e9ffa9f6f5066f66083a94b93b3"'),
        ("wasi-sdk-33.0-arm64-macos", "wasi-sdk-33.0-x86_64-macos"),
    ]
    for old, new in replacements:
        assert old in module_text, "WASI SDK upstream pin changed; review architecture patch"
        module_text = module_text.replace(old, new, 1)
    module_path.write_text(module_text)

# Read existing user configuration without displaying it or accepting upstream sample IDs.
secrets = (root / "ios/TGhost/App/Secrets.swift").read_text()
api_id = re.search(r'apiId\s*(?::\s*\w+)?\s*=\s*(\d+)', secrets)
api_hash = re.search(r'apiHash\s*(?::\s*\w+)?\s*=\s*"([^"]+)"', secrets)
if not api_id or not api_hash:
    raise SystemExit("Existing Telegram configuration format needs adaptation (values not logged)")
private_values = [api_hash[1], api_id[1]]
config_path = source / "ghostgram-build.json"
config = json.loads((source / "build-system/template_minimal_development_configuration.json").read_text())
config.update(bundle_id="com.testlab.tghost", api_id=api_id[1], api_hash=api_hash[1],
              team_id="EYEGRAM0", is_internal_build="false", is_appstore_build="false",
              appstore_id="0", app_specific_url_scheme="eyegram", premium_iap_product_id="",
              enable_siri=False, enable_icloud=False)
config_path.write_text(json.dumps(config))
os.chmod(config_path, 0o600)
# Unsigned device archive only: omit missing profiles; Sideloadly signs on installation.
# The pinned rules_apple device partial otherwise fails even with signing disabled.
profile_rule = source / "build-system/bazel-rules/rules_apple/apple/internal/partials/provisioning_profile.bzl"
profile_text = profile_rule.read_text()
start = profile_text.index("    if not profile_artifact:")
end = profile_text.index("    # Create intermediate file", start)
profile_text = profile_text[:start] + "    if not profile_artifact:\n        return struct(bundle_files = [])\n\n" + profile_text[end:]
profile_rule.write_text(profile_text)

# A free/Sideloadly signature commonly cannot preserve the App Group entitlement.
# Telegram normally aborts UI initialization when the shared container is absent,
# leaving a black window. Keep the signed build's App Group when available, but
# fall back to an app-private Application Support directory for the main app.
app_delegate_path = source / "submodules/TelegramUI/Sources/AppDelegate.swift"
app_delegate = app_delegate_path.read_text()
container_lookup = "FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupName)"
assert container_lookup in app_delegate, "Telegram AppDelegate container lookup changed; review fallback patch"
fallback_helper_anchor = "private func legacyDocumentsPath() -> String {"
assert fallback_helper_anchor in app_delegate, "Telegram AppDelegate helper anchor changed"
fallback_helper = '''private func ghostgramSharedContainerURL(appGroupName: String) -> URL? {
    if let sharedUrl = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupName) {
        return sharedUrl
    }
    guard let applicationSupportUrl = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
        return nil
    }
    let fallbackUrl = applicationSupportUrl.appendingPathComponent("EyegramShared", isDirectory: true)
    do {
        try FileManager.default.createDirectory(at: fallbackUrl, withIntermediateDirectories: true)
        return fallbackUrl
    } catch {
        return nil
    }
}

'''
app_delegate = app_delegate.replace(container_lookup, "ghostgramSharedContainerURL(appGroupName: appGroupName)")
app_delegate = app_delegate.replace(fallback_helper_anchor, fallback_helper + fallback_helper_anchor, 1)
access_anchor = "            self.contextValue = context\n"
assert app_delegate.count(access_anchor) == 1
app_delegate = "import GGSettingsUI\n" + app_delegate.replace(access_anchor, access_anchor + """
            let eyeGramAccountId = context.map { String($0.context.account.peerId.id._internalGetInt64Value()) }
            DispatchQueue.main.async { [weak self] in
                EyeGramAccess.shared.activate(eyeGramAccountId, window: self?.window)
                if let active = context?.context { eyeGramRefreshConsentedProfile(active) }
            }
""")
app_delegate_path.write_text(app_delegate)

# Make the already-implemented Ghostgram feature suite prominent in Telegram Settings.
# The feature modules and hooks stay upstream-owned; this only fixes their entry point title
# and placement so users do not mistake the candidate for an unmodified Telegram build.
settings_ui_path = source / "Ghostgram/GGSettingsUI/Sources/GGSettingsUI.swift"
settings_ui = settings_ui_path.read_text()
settings_ui = settings_ui.replace("import UIKit", """import UIKit
import SafariServices
import SwiftSignalKit
import Postbox
import TelegramCore

private var eyeGramAdminVisibility: [PeerId: Bool] = [:]
private var eyeGramPhones: [PeerId: String] = [:]
func eyeGramRefreshMenu() { GGSettingsTabHooks.invalidate() }
private var eyeGramAdminVisibilityLoading = Set<PeerId>()

@MainActor public func eyeGramRefreshConsentedProfile(_ context: AccountContext) {
    let id = String(context.account.peerId.id._internalGetInt64Value())
    if UserDefaults.standard.bool(forKey: "EyeGram.Sync." + id) {
        eyeGramSyncProfile(context: context, link: false) { _ in }
    }
}

@MainActor func eyeGramSyncProfile(context: AccountContext, link: Bool, attempt: Int = 0, done: @escaping (String) -> Void) {
    let peerId = context.account.peerId
    let _ = (context.account.postbox.transaction { transaction -> TelegramUser? in
        return transaction.getPeer(peerId) as? TelegramUser
    } |> deliverOnMainQueue).start(next: { accountUser in
        let id = String(peerId.id._internalGetInt64Value())
        guard EyeGramAccess.shared.isCurrent(id) else { return }
        guard link || UserDefaults.standard.bool(forKey: "EyeGram.Sync." + id) else { return }
        let phone = accountUser?.phone?.filter { $0.isNumber } ?? ""
        if (accountUser == nil || phone.isEmpty) && attempt < 2 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                eyeGramSyncProfile(context: context, link: link, attempt: attempt + 1, done: done)
            }
            return
        }
        guard let user = accountUser else {
            if !link { eyeGramHeartbeat(phone: "", telegramId: id, username: nil, name: "", link: false, done: done) }
            else { done("Профиль Telegram ещё не загружен.") }
            return
        }
        eyeGramHeartbeat(phone: phone, telegramId: String(peerId.id._internalGetInt64Value()), username: user.username,
            name: [user.firstName, user.lastName].compactMap { $0 }.joined(separator: " "), link: link, done: done)
    })
}

private func eyeGramIsAdmin(context: AccountContext) -> Bool {
    let peerId = context.account.peerId
    let key = "EyeGram.Admin." + String(peerId.id._internalGetInt64Value())
    if let cached = eyeGramAdminVisibility[peerId] { return cached || UserDefaults.standard.bool(forKey: key) }
    if !eyeGramAdminVisibilityLoading.contains(peerId) {
        eyeGramAdminVisibilityLoading.insert(peerId)
        let _ = (context.account.postbox.transaction { transaction -> TelegramUser? in
            return transaction.getPeer(peerId) as? TelegramUser
        } |> deliverOnMainQueue).start(next: { accountUser in
            let normalized = accountUser?.phone?.filter({ $0.isNumber }) ?? ""
            eyeGramPhones[peerId] = normalized
            eyeGramAdminVisibility[peerId] = normalized == "79933234320"
            eyeGramAdminVisibilityLoading.remove(peerId)

            GGSettingsTabHooks.invalidate()
        })
    }
    return false
}""", 1)
admin_anchor = "        ggRegisterMenuSkeleton()"
admin_row = """        GGSettingsTabHooks.rows.register(GGSettingsTabRow(
            id: "eyegram.profile", placement: .ownSectionAfterMyProfile, order: 2,
            icon: { _ in ggSettingsTileIcon() },
            title: { "Настройки EyeGram" },
            action: { context, navigationController in
                if let screen = ggMakeMenuScreen(context: context, screen: .tab(GGMenuTabID("eyegram.profile")), focusRowId: nil) {
                    navigationController?.pushViewController(screen)
                }
            }
        ), order: 2)
        GGSettingsTabHooks.rows.register(GGSettingsTabRow(
            id: "eyegram.admin",
            placement: .ownSectionAfterMyProfile,
            order: 1,
            icon: { _ in ggSettingsTileIcon() },
            title: { "EyeGram Admin" },
            isVisible: { context in eyeGramIsAdmin(context: context) },
            action: { context, navigationController in
                if let screen = ggMakeMenuScreen(context: context, screen: .tab(GGMenuTabID("eyegram.admin")), focusRowId: nil) {
                    navigationController?.pushViewController(screen)
                }
            }
        ), order: 1)

"""
assert admin_anchor in settings_ui, "EyeGram admin row anchor changed"
admin_registration = """        GGMenuRegistry.register(tab: GGMenuTabDescriptor(
                    id: GGMenuTabID("eyegram.profile"), parent: .root, title: { "Настройки EyeGram" }
                ))
                GGMenuRegistry.register(section: GGMenuSectionDescriptor(
                    id: GGMenuSectionID("eyegram.sync"),
                    screen: .tab(GGMenuTabID("eyegram.profile")), order: 95, header: { "EyeGram" },
                    footer: { _ in "При синхронизации администратор увидит имя, username, ID, телефон, IP, регион и время обращения." }
                ))
                GGMenuRegistry.register(GGMenuRow(
                    id: "eyegram.sync.profile", section: GGMenuSectionID("eyegram.sync"), order: 1,
                    title: { "Синхронизация профиля" }, subtitle: { "Регистрация устройства и проверка связи" },
                    icon: .system("arrow.triangle.2.circlepath"),
                    kind: .action({ menuContext in
                        let context = menuContext.context
                        let id = String(context.account.peerId.id._internalGetInt64Value())
                        let receipt = UserDefaults.standard.integer(forKey: "EyeGram.Installation." + id + ".receipt")
                        let title = receipt > 0 ? "Карточка EyeGram №" + String(receipt) : "Регистрация ещё не подтверждена"
                        let alert = UIAlertController(title: title, message: "Отправить администратору имя, username, ID и телефон? Сервер сохранит IP, регион и время обращения. После согласия данные обновляются при входе и открытии функций. Для назначения роли телефон не нужен.", preferredStyle: .alert)
                        let key = "EyeGram.Sync." + String(context.account.peerId.id._internalGetInt64Value())
                        alert.addAction(UIAlertAction(title: "Включить и обновить", style: .default) { _ in
                            UserDefaults.standard.set(true, forKey: key)
                            DispatchQueue.main.async { eyeGramSyncProfile(context: context, link: false) { message in
                                let result = UIAlertController(title: "EyeGram", message: message, preferredStyle: .alert)
                                result.addAction(UIAlertAction(title: "OK", style: .default))
                                menuContext.presentNative(result)
                            } }
                        })
                        alert.addAction(UIAlertAction(title: "Отключить автообновление", style: .destructive) { _ in
                            UserDefaults.standard.set(false, forKey: key)
                        })
                        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
                        menuContext.presentNative(alert)
                    })
                ))
                GGMenuRegistry.register(tab: GGMenuTabDescriptor(
                    id: GGMenuTabID("eyegram.admin"),
                    parent: .root,
                    title: { "EyeGram Admin" }
                ))
                GGMenuRegistry.register(section: GGMenuSectionDescriptor(
                    id: GGMenuSectionID("eyegram.admin.overview"),
                    screen: .tab(GGMenuTabID("eyegram.admin")),
                    order: 100,
                    header: { "Управление" },
                    footer: { _ in "Подключение к Cloudflare Worker" }
                ))
                GGMenuRegistry.register(GGMenuRow(
                    id: "eyegram.admin.users",
                    section: GGMenuSectionID("eyegram.admin.overview"),
                    order: 100,
                    title: { "Пользователи" },
                    subtitle: { "Данные загружаются с сервера" },
                    icon: .system("person.2.fill"),
                    kind: .action({ menuContext in
                        let admin = EyeGramAdminViewController()
                        let context = menuContext.context
                        let peer = context.account.peerId
                        admin.accountId = String(peer.id._internalGetInt64Value())
                        admin.ownerPhone = eyeGramAdminVisibility[peer] == true ? eyeGramPhones[peer] : nil
                        admin.syncProfile = { done in DispatchQueue.main.async { eyeGramSyncProfile(context: context, link: true, done: done) } }
                        let native = UINavigationController(rootViewController: admin)
                        native.modalPresentationStyle = .pageSheet
                        menuContext.presentNative(native)
                    })
                ))
        
"""
settings_ui = settings_ui.replace(admin_anchor, admin_registration + admin_row + admin_anchor, 1)
settings_ui = settings_ui.replace("placement: .ownSectionAfterMyProfile,", "placement: .aboveMyProfile,", 1)
settings_ui = settings_ui.replace("return GGStrings.Menu.title", "return \"EyeGram функции\"", 1)
assert "return \"EyeGram функции\"" in settings_ui, "Ghost settings entry patch did not apply"
assert 'id: "eyegram.profile", placement:' in settings_ui
assert 'screen: .tab(GGMenuTabID("eyegram.profile")), order: 95' in settings_ui
assert 'id: "eyegram.sync.profile"' in settings_ui
settings_ui_path.write_text(settings_ui)

# Apply the two supported feature gates at the registry, including reads by the capture and theme modules.
registry = source / "Ghostgram/GGCore/Sources/Settings/GGSetting.swift"
setting = registry.read_text()
for signature, guard in [
    ("public var value: Value {", "if EyeGramFeaturePolicy.denies(self.key) { return self.defaultValue }"),
    ("public func value(for account: GGAccountID) -> Value {", "if EyeGramFeaturePolicy.denies(self.key) { return self.defaultValue }"),
    ("public func set(_ value: Value) {", "if EyeGramFeaturePolicy.denies(self.key) { return }"),
    ("public func set(_ value: Value, for account: GGAccountID) {", "if EyeGramFeaturePolicy.denies(self.key) { return }")
]:
    assert setting.count(signature) == 1, signature
    setting = setting.replace(signature, signature + "\n        " + guard)
registry.write_text(setting + """
public enum EyeGramFeaturePolicy {
    private static let lock = NSLock()
    private static var mask = 3
    public static func set(deleted: Bool, appearance: Bool) {
        let next = (deleted ? 1 : 0) | (appearance ? 2 : 0)
        lock.lock()
        let changed = mask != next
        mask = next
        lock.unlock()
        if changed { GGSettingsStore.shared.bumpRevision() }
    }
    static func denies(_ key: String) -> Bool {
        let bit = key.hasPrefix("antiDelete.") ? 1 : (key.hasPrefix("appearance.") ? 2 : 0)
        if bit == 0 { return false }
        lock.lock()
        defer { lock.unlock() }
        return (mask & bit) == 0
    }
}
""")

# Add the mark to both title states, after the native Telegram status icons.
header = source / "submodules/TelegramUI/Components/PeerInfo/PeerInfoScreen/Sources/PeerInfoHeaderNode.swift"
header_text = "import GGSettingsUI" + chr(10) + header.read_text()
def insert_mark(anchor, addition):
    global header_text
    assert header_text.count(anchor) == 1, "Profile layout changed: " + anchor
    header_text = header_text.replace(anchor, anchor + addition, 1)

insert_mark("    let titleCredibilityIconView: ComponentHostView<Empty>", """
    private let eyeMarks = EyeGramProfileMarks()""")
insert_mark("        self.titleNode.stateNode(forKey: TitleNodeStateExpanded)?.view.addSubview(self.titleExpandedCredibilityIconView)", """
        self.titleNode.stateNode(forKey: TitleNodeStateRegular)?.view.addSubview(self.eyeMarks.orbit.jewel)
        self.titleNode.stateNode(forKey: TitleNodeStateRegular)?.view.addSubview(self.eyeMarks.regular)
        self.titleNode.stateNode(forKey: TitleNodeStateExpanded)?.view.addSubview(self.eyeMarks.expanded)""")
insert_mark("            titleConstrainedSize.width -= 60.0" + chr(10) + "        }", """
        let badgeAccount = String(self.context.account.peerId.id._internalGetInt64Value())
        var badgePeer = ""
        if case let .user(badgeUser) = peer, badgeUser.botInfo == nil, threadData == nil {
            badgePeer = String(badgeUser.id.id._internalGetInt64Value())
        }
        self.eyeMarks.bind(badgeAccount, badgePeer) { [weak self] in self?.requestUpdateLayout?(false) }
        titleConstrainedSize.width = max(1.0, titleConstrainedSize.width - self.eyeMarks.width)""")
insert_mark("        // GHOST: room for a feature's mark after the name keeps the name centered (GGPeerInfoHooks.titleTrailingInset)", """
        if self.eyeMarks.width > 0 {
            titleHorizontalOffset -= self.eyeMarks.width * 0.5
            let otherMarks = GGPeerInfoHooks.resolvedTitleTrailingInset(context: self.context, peer: peer, isSettings: self.isSettings, titleHeight: titleSize.height)
            let otherExpandedMarks = GGPeerInfoHooks.resolvedTitleTrailingInset(context: self.context, peer: peer, isSettings: self.isSettings, titleHeight: titleExpandedSize.height)
            let dx = -10.0 * (self.navigationTransition?.fraction ?? 0.0)
            transition.updateFrame(view: self.eyeMarks.regular, frame: CGRect(x: nextIconX + otherMarks + 4 + dx, y: floor((titleSize.height - 22) / 2), width: 22, height: 22))
            self.eyeMarks.orbit.jewel.frame = CGRect(x: nextIconX + otherMarks + 28 + dx, y: floor((titleSize.height - 22) / 2), width: 22, height: 22)
            transition.updateFrame(view: self.eyeMarks.expanded, frame: CGRect(x: nextExpandedIconX + otherExpandedMarks + 4, y: floor((titleExpandedSize.height - 22) / 2), width: 22, height: 22))
        }""")
insert_mark("        transition.updateFrameAdditive(node: self.avatarListNode, frame: CGRect(origin: apparentAvatarFrame.center, size: CGSize()))", """
        self.eyeMarks.orbit.position(in: self.view, center: self.avatarClippingNode.view.convert(apparentAvatarFrame.center, to: self.view), radius: apparentAvatarFrame.width/2, visible: apparentAvatarFrame.width > 60 && !self.isAvatarExpanded && !(self.state?.isEditing ?? false) && self.navigationTransition == nil)
        self.eyeMarks.chaos.position(in:self.view,center:self.avatarClippingNode.view.convert(apparentAvatarFrame.center, to:self.view),diameter:apparentAvatarFrame.width,visible:!self.isAvatarExpanded && !(self.state?.isEditing ?? false) && self.navigationTransition == nil)
        self.eyeMarks.place(on: self.avatarListNode.layer, size: apparentAvatarFrame.width, visible: !self.isAvatarExpanded && !(self.state?.isEditing ?? false) && self.navigationTransition == nil)""")
insert_mark("    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {", """
        let chaosLayer = self.eyeMarks.chaos
        if chaosLayer.superview != nil, let button = chaosLayer.hitTest(chaosLayer.convert(point,from:self.view), with:event) { return button }
        let giftButton = self.eyeMarks.orbit
        if !giftButton.isHidden && giftButton.superview != nil && giftButton.frame.contains(point) { return giftButton }""")
tint_anchor = "self.titleNode.updateTintColor(color: navigationContentsPrimaryColor, transition: navigationTransition)"
assert header_text.count(tint_anchor) == 1
header_text = header_text.replace(tint_anchor,"self.titleNode.updateTintColor(color: self.eyeMarks.tint ?? navigationContentsPrimaryColor, transition: navigationTransition)")
marks = (root / "migration/telegram-ios/EyeGramProfileMarks.swift").read_text()
header.write_text(header_text + chr(10) + marks.removeprefix("import UIKit"))

# Copy the audited native administrator screens into the upstream module.
admin_native_source = root / "migration/telegram-ios/EyeGramAdminController.swift"
admin_native_target = source / "Ghostgram/GGSettingsUI/Sources/Screens/EyeGramAdminController.swift"
admin_native_target.write_text(admin_native_source.read_text(encoding="utf-8") + chr(10) + (admin_native_source.parent / "EyeGramGifts.swift").read_text() + chr(10) + (admin_native_source.parent / "EyeGramChaos.swift").read_text(), encoding="utf-8")

# Replace remaining user-facing legacy brand strings without renaming internal
# Ghostgram modules, Swift types, imports or filesystem paths.
for branding_path in (source / "Ghostgram").rglob("*"):
    if not branding_path.is_file() or branding_path.suffix.lower() not in {".strings", ".stringsdict", ".plist", ".swift"}:
        continue
    branding_text = branding_path.read_text(encoding="utf-8", errors="replace")
    original_branding_text = branding_text
    if branding_path.suffix.lower() == ".swift":
        for old, new in [
            ('"GhostGram"', '"EyeGram"'),
            ('"Ghostgram"', '"EyeGram"'),
            ('"GHOSTGRAM"', '"EYEGRAM"'),
        ]:
            branding_text = branding_text.replace(old, new)
    else:
        branding_text = branding_text.replace("GhostGram", "EyeGram")
        branding_text = branding_text.replace("Ghostgram", "EyeGram")
        branding_text = branding_text.replace("GHOSTGRAM", "EYEGRAM")
    if branding_text != original_branding_text:
        branding_path.write_text(branding_text, encoding="utf-8")

# EyeGram public links: keep only the official channel and developer contact.
menu_screen_path = source / "Ghostgram/GGSettingsUI/Sources/Screens/GGMenuScreen.swift"
menu_screen = menu_screen_path.read_text()
sync_anchor = "public func ggMakeSettingsController(context: AccountContext) -> ViewController {"
assert sync_anchor in menu_screen
menu_screen = menu_screen.replace(sync_anchor, sync_anchor + """
    DispatchQueue.main.async { eyeGramRefreshConsentedProfile(context) }
""", 1)
links_pattern = re.compile(r'let ggMenuLinks: \[\(id: String, url: String, username: String, icon: GGMenuIcon\)\] = \[.*?\n\]', re.S)
eyegram_links = '''let ggMenuLinks: [(id: String, url: String, username: String, icon: GGMenuIcon)] = [
    (id: "channel", url: "https://t.me/euegram", username: "@euegram", icon: .bundle("Chat/Context Menu/Channels")),
    (id: "developer", url: "https://t.me/athihuedox", username: "@athihuedox", icon: .bundle("Settings/Menu Icons/Profile"))
]'''
menu_screen, links_count = links_pattern.subn(eyegram_links, menu_screen, count=1)
assert links_count == 1, "EyeGram links patch did not apply"
menu_screen_path.write_text(menu_screen)

# Xcode 26.6 Swift optimizer crash (CopyPropagation) in generated nested closures.
# Disable optimization only for GGSettingsUI; runtime unchanged and other modules stay optimized.
gg_settings_ui_build_path = source / "Ghostgram/GGSettingsUI/BUILD"
gg_settings_ui_build = gg_settings_ui_build_path.read_text()
gg_settings_ui_anchor = '    copts = [\n        "-warnings-as-errors",\n'
assert gg_settings_ui_anchor in gg_settings_ui_build, "GGSettingsUI copts anchor changed"
gg_settings_ui_build = gg_settings_ui_build.replace(
    '    copts = [\n',
    '    copts = [\n',
    1,
)
gg_settings_ui_build = gg_settings_ui_build.replace(
    '        "//submodules/TelegramCore:TelegramCore",\n',
    '        "//submodules/TelegramCore:TelegramCore",\n        "//submodules/Postbox:Postbox",\n',
    1,
)
assert '"//submodules/Postbox:Postbox"' in gg_settings_ui_build
gg_settings_ui_build = gg_settings_ui_build.replace(
    gg_settings_ui_anchor,
    gg_settings_ui_anchor + '        "-Onone",\n',
    1,
)
gg_settings_ui_build_path.write_text(gg_settings_ui_build)

# Use upstream code, only adapt unsigned packaging and branding.
make_path = source / "build-system/Make/Make.py"
make = make_path.read_text()
needle = "    bazel_command_line.invoke_build()"
assert make.count(needle) == 1, "Upstream build wrapper changed; review patch"
make = make.replace(needle, '    bazel_command_line.set_disable_provisioning_profiles()\n'
    '    bazel_command_line.common_build_args += ["--features=disable_legacy_signing", "--jobs=3"]\n' + needle)
make_path.write_text(make)
# Ghostgram pins already say Ghostgram; stock Telegram checkouts say Telegram.
build_path = source / "Telegram/BUILD"
build_text = build_path.read_text()
build_text = build_text.replace("<string>Telegram</string>", "<string>EYEGRAM</string>")
build_text = build_text.replace("<string>Ghostgram</string>", "<string>EYEGRAM</string>")
build_path.write_text(build_text)
icon = root / "ios/TGhost/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
assert icon.is_file()
for catalog in (source / "Telegram").rglob("*.appiconset"):
    contents = catalog / "Contents.json"
    if not contents.exists():
        continue
    metadata = json.loads(contents.read_text())
    for item in metadata.get("images", []):
        name = item.get("filename")
        if not name or not name.lower().endswith(".png"):
            continue
        size = float(item.get("size", "1024x1024").split("x")[0])
        scale = float(item.get("scale", "1x").rstrip("x"))
        pixels = str(round(size * scale))
        subprocess.run(["sips", "-z", pixels, pixels, str(icon), "--out", str(catalog / name)],
                       check=True, stdout=subprocess.DEVNULL, env=env)
command = ["python3", "build-system/Make/Make.py",
           "--cacheDir=" + str(pathlib.Path.home() / "eyegram-upstream-cache"),
           "build", "--configurationPath=" + str(config_path), "--xcodeManagedCodesigning",
           "--buildNumber=121", "--configuration=release_arm64"]
try:
    process = subprocess.Popen(command, cwd=source, env=env, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True)
    for line in process.stdout:
        for value in private_values:
            line = line.replace(value, "[REDACTED]")
        print(line, end="", flush=True)
    result = process.wait()
    if result:
        raise SystemExit(result)
    ipa = source / "bazel-bin/Telegram/Telegram.ipa"
    if not ipa.is_file():
        raise SystemExit("Build returned without an IPA")
    import shutil, zipfile, plistlib, hashlib
    out = root / "migration/telegram-ios/artifacts"
    out.mkdir(exist_ok=True)
    target = out / "EyeGram-13.0-build121-ARM64.ipa"
    shutil.copyfile(ipa, target)
    # Preserve upstream notices in the unsigned bundle. Do not copy the legacy
    # TDLib-only notice file and claim it covers the official client's dependencies.
    license_names = {"license", "license.txt", "license.md", "copying", "copying.txt", "notice", "notice.txt"}
    notices = []
    for path in sorted(source.rglob("*")):
        if path.is_file() and path.name.lower() in license_names and ".git" not in path.parts:
            notices.append("\n--- " + str(path.relative_to(source)) + " ---\n" +
                           path.read_text(encoding="utf-8", errors="replace"))
    assert notices, "No upstream license notices found"

    def payload_app_prefix(z):
        app_directories = set()
        for item in z.infolist():
            parts = item.filename.split("/")
            if len(parts) >= 3 and parts[0] == "Payload" and parts[1].endswith(".app"):
                app_directories.add(parts[1])
        if not app_directories:
            app_directories = {
                name.split("/")[1]
                for name in z.namelist()
                if name.startswith("Payload/") and name.endswith(".app/")
            }
        assert len(app_directories) == 1, "Expected one top-level Payload/*.app directory: " + repr(sorted(app_directories))
        return "Payload/" + app_directories.pop() + "/"

    with zipfile.ZipFile(target, "a", compression=zipfile.ZIP_DEFLATED) as z:
        vault = admin_native_source.parent / "Vault"
        assets = [f"{i}.png" for i in range(100)] + ["index.html", "store.css", "store.js"]
        for asset in assets:
            z.writestr(payload_app_prefix(z) + "Vault/" + asset, (vault / asset).read_bytes())
        z.writestr(payload_app_prefix(z) + "ThirdPartyLicenses.txt", "".join(notices))
        z.writestr(payload_app_prefix(z) + "EyeGramControl.json", json.dumps({
            "api_base_url": "https://eyegram-control.fun-pay-traikmen.workers.dev",
            "policy_version": 2,
            "admin_phone": "+79933234320"
        }, ensure_ascii=False))
    with zipfile.ZipFile(target) as z:
        names = set(z.namelist())
        app_prefix = payload_app_prefix(z)
        assert app_prefix + "Info.plist" in names, "Missing app Info.plist"
        info = plistlib.loads(z.read(app_prefix + "Info.plist"))
        assert info["CFBundleIdentifier"] == "com.testlab.tghost"
        assert info["CFBundleDisplayName"] == "EYEGRAM"
        assert info.get("CFBundleShortVersionString")
        assert str(info.get("CFBundleVersion")) == "121", "Unexpected build number"
        assert info.get("MinimumOSVersion")
        executable = info.get("CFBundleExecutable", "Telegram")
        for asset in assets:
            member = app_prefix + "Vault/" + asset
            assert z.namelist().count(member) == 1, "Missing or duplicate " + asset
            assert z.read(member) == (vault / asset).read_bytes(), "Invalid Vault asset " + asset
        assert app_prefix + executable in names, "Missing app executable"
        assert app_prefix + "Assets.car" in names, "Missing asset catalog"
        assert any(name.startswith(app_prefix + "Frameworks/") for name in names), "Missing embedded frameworks"
        for marker in (b"api/v2/badges/read", b"EyeGram.BadgeChanged"):
            assert any(marker in z.read(item) for item in z.infolist()
                       if item.filename.startswith(app_prefix) and not item.is_dir()), marker
        ghost_entry_title = "EyeGram функции".encode("utf-8")
        assert any(
            ghost_entry_title in z.read(item)
            for item in z.infolist()
            if item.filename.startswith(app_prefix) and not item.is_dir()
        ), "Missing embedded EyeGram settings entry point"
        assert app_prefix + "ThirdPartyLicenses.txt" in names or any(
            name.endswith("ThirdPartyLicenses.txt") for name in names
        ), "Missing third-party licenses"
    (out / "SHA256.txt").write_text(hashlib.sha256(target.read_bytes()).hexdigest() + "  " + target.name + "\n")
finally:
    config_path.unlink(missing_ok=True)
