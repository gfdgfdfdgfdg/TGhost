import UIKit
import LocalAuthentication
import Security
import CryptoKit
import Network
import AVFoundation
import CoreImage
import ImageIO

final class PhantomStore {
    private static let io = DispatchQueue(label: "chat.private.storage", qos: .userInitiated)
    private let scope: String
    init(_ identity: String) { scope = PhantomCipher.digest(identity) }
    func name(_ feature: String) -> String { "eg.local.v1." + scope + "." + feature }
    func flag(_ feature: String) -> Bool { UserDefaults.standard.bool(forKey: name(feature)) }
    func number(_ feature: String) -> Int { UserDefaults.standard.integer(forKey: name(feature)) }
    func set(_ feature: String, _ value: Any?) { UserDefaults.standard.set(value, forKey: name(feature)) }
    private func key(_ address: String, create: Bool, context: LAContext?) throws -> SymmetricKey {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.eyegram.chat.v1", kSecAttrAccount as String: address]
        var read = query
        read[kSecReturnData as String] = true
        if let context { read[kSecUseAuthenticationContext as String] = context }
        var result: CFTypeRef?
        let status = SecItemCopyMatching(read as CFDictionary, &result)
        if status == errSecSuccess, let bytes = result as? Data { return SymmetricKey(data: bytes) }
        guard status == errSecItemNotFound && create else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        let fresh = SymmetricKey(size: .bits256)
        var add = query
        add[kSecValueData as String] = fresh.withUnsafeBytes { Data($0) }
        if context != nil {
            guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil) else { throw CocoaError(.fileWriteNoPermission) }
            add[kSecAttrAccessControl as String] = access
        } else {
            add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        }
        let added = SecItemAdd(add as CFDictionary, nil)
        guard added == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(added)) }
        return fresh
    }
    func access(vault: Bool = false, change: @escaping (inout [PhantomRecord]) -> Void = { _ in }, completion: @escaping (Result<[PhantomRecord], Error>) -> Void) {
        let context = vault ? LAContext() : nil
        let work = {
            Self.io.async {
                let response = Result<[PhantomRecord], Error> {
                    let fm = FileManager.default
                    var dir = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("PrivateChat", isDirectory: true)
                    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
                    var values = URLResourceValues()
                    values.isExcludedFromBackup = true
                    try dir.setResourceValues(values)
                    let address = self.name(vault ? "vault" : "memory")
                    let url = dir.appendingPathComponent(address)
                    let exists = fm.fileExists(atPath: url.path)
                    let key = try self.key(address, create: !exists, context: context)
                    var rows = exists ? try PhantomCipher.open(Data(contentsOf: url), key: key, scope: address) : []
                    rows = PhantomCipher.prune(rows, days: max(1, self.number("days")))
                    change(&rows)
                    guard rows.count <= 500, rows.reduce(0, { $0 + ($1.file?.count ?? 0) + $1.text.utf8.count }) <= 24 * 1024 * 1024 else { throw CocoaError(.fileWriteOutOfSpace) }
                    if rows.isEmpty {
                        if exists { try fm.removeItem(at: url) }
                    } else {
                        try PhantomCipher.seal(rows, key: key, scope: address).write(to: url, options: [.atomic, .completeFileProtection])
                    }
                    return rows
                }
                context?.invalidate()
                DispatchQueue.main.async { completion(response) }
            }
        }
        if let context {
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Открыть личный сейф чата") { ok, error in
                if ok { work() } else { DispatchQueue.main.async { completion(.failure(error ?? CocoaError(.userCancelled))) } }
            }
        } else { work() }
    }
}

final class PhantomSession: NSObject {
    let store: PhantomStore
    private var tokens = [NSObjectProtocol]()
    private var monitor: NWPathMonitor?
    private weak var root: UIView?
    private weak var host: UIView?
    private let cover = UIButton(type: .custom)
    private let cancel = UIButton(type: .system)
    private var send: Timer?
    private var night: Timer?
    private var wifi = false
    private var draft: DispatchWorkItem?
    private var lastDraft = ""
    var panel: UINavigationController?
    var onMask: ((Bool) -> Void)?
    var visible: Bool { root?.window != nil && cover.superview == nil && UIApplication.shared.applicationState == .active }
    init(scope: String) {
        store = PhantomStore(scope)
        super.init()
        cover.backgroundColor = .systemBackground
        cover.setTitleColor(.label, for: .normal)
        cover.titleLabel?.numberOfLines = 0
        cover.titleLabel?.textAlignment = .center
        cover.accessibilityViewIsModal = true
        cancel.layer.cornerRadius = 17
        cancel.backgroundColor = .secondarySystemBackground
        cancel.addTarget(self, action: #selector(stop), for: .touchUpInside)
    }
    deinit { if root != nil || !tokens.isEmpty { detach() } }
    func attach(_ root: UIView, host: UIView) {
        self.root = root
        self.host = host
        if tokens.isEmpty {
            for name in [UIApplication.willResignActiveNotification, UIApplication.didBecomeActiveNotification, UIApplication.didEnterBackgroundNotification, UIScreen.capturedDidChangeNotification] {
                tokens.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                    guard let self else { return }
                    let away = note.name == UIApplication.willResignActiveNotification || note.name == UIApplication.didEnterBackgroundNotification
                    if away { self.stop() }
                    if note.name == UIApplication.didEnterBackgroundNotification {
                        self.panel?.dismiss(animated: false)
                        self.panel = nil
                    }
                    self.refresh(away: away)
                })
            }
        }
        configure()
    }
    func configure() {
        monitor?.cancel()
        monitor = nil
        night?.invalidate()
        night = nil
        if store.flag("wifi") {
            let path = NWPathMonitor()
            path.pathUpdateHandler = { [weak self] info in
                DispatchQueue.main.async {
                    self?.wifi = info.usesInterfaceType(.wifi)
                    self?.refresh()
                }
            }
            monitor = path
            path.start(queue: DispatchQueue.global(qos: .utility))
        }
        if store.flag("night") {
            night = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        }
        refresh()
    }
    func refresh(away: Bool = false) {
        guard let root else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let captured = store.flag("capture") && UIScreen.main.isCaptured
        let mask = store.flag("alias") || (store.flag("wifi") && wifi) || (store.flag("night") && (hour >= 23 || hour < 7))
        let inactive = away || UIApplication.shared.applicationState != .active
        let hidden = captured || (inactive && (store.flag("switcher") || panel != nil))
        onMask?(hidden || mask)
        if captured {
            panel?.dismiss(animated: false)
            panel = nil
        }
        if hidden {
            stop()
            root.endEditing(true)
            let parent = inactive ? (root.window as UIView? ?? root) : root
            cover.frame = parent.bounds
            cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            cover.setTitle(inactive ? "•••" : "Запись экрана\nПереписка скрыта", for: .normal)
            parent.addSubview(cover)
        } else { cover.removeFromSuperview() }
    }
    func presenter() -> UIViewController? {
        guard var controller = root?.window?.rootViewController else { return nil }
        while let child = controller.presentedViewController {
            if child.isBeingDismissed { return nil }
            controller = child
        }
        return controller
    }
    func authorize(_ success: @escaping () -> Void) {
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Подтвердите доступ к чату") { [weak self] ok, _ in
            DispatchQueue.main.async {
                if ok { success() } else if let presenter = self?.presenter() {
                    let alert = UIAlertController(title: "Доступ не подтверждён", message: "Подтвердите личность с помощью Face ID или кода устройства.", preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "ОК", style: .default))
                    presenter.present(alert, animated: true)
                }
            }
        }
    }
    func detach() {
        stop()
        draft?.cancel()
        draft = nil
        lastDraft = ""
        night?.invalidate()
        monitor?.cancel()
        tokens.forEach { NotificationCenter.default.removeObserver($0) }
        tokens.removeAll()
        cover.removeFromSuperview()
        onMask?(false)
        root = nil
        host = nil
        panel?.dismiss(animated: false)
        panel = nil
        if store.flag("clean") { store.access(change: { $0.removeAll { $0.type == "Черновик" } }, completion: { _ in }) }
    }
    @objc func stop() {
        send?.invalidate()
        send = nil
        cancel.removeFromSuperview()
    }
    func delay(_ body: NSAttributedString, valid: @escaping () -> Bool, proceed: @escaping () -> Void) -> Bool {
        let seconds = store.number("delay")
        guard [3,5,10,15].contains(seconds), !body.string.isEmpty, let host, visible else { return false }
        if send != nil { stop(); return true }
        lastDraft = body.string
        var left = seconds
        cancel.frame = CGRect(x: max(0, (host.bounds.width - 244) / 2), y: host.safeAreaInsets.top + 10, width: min(244, host.bounds.width), height: 44)
        cancel.autoresizingMask = [.flexibleLeftMargin,.flexibleRightMargin,.flexibleBottomMargin]
        cancel.setTitle("Отменить отправку · \(left) с", for: .normal)
        host.addSubview(cancel)
        send = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
            guard let self, self.visible, valid() else { timer.invalidate(); self?.stop(); return }
            left -= 1
            if left == 0 { self.stop(); proceed() }
            else { self.cancel.setTitle("Отменить отправку · \(left) с", for: .normal) }
        }
        return true
    }
    func track(_ text: String) {
        if send == nil && !store.flag("drafts") {
            lastDraft = ""
            draft?.cancel()
            return
        }
        guard text != lastDraft else { return }
        lastDraft = text
        stop()
        draft?.cancel()
        guard visible, store.flag("drafts"), !text.isEmpty else { return }
        let job = DispatchWorkItem { [weak self] in
            guard let self, self.visible, self.store.flag("drafts") else { return }
            self.store.access(change: { rows in
                guard rows.first(where: { $0.type == "Черновик" })?.text != text else { return }
                rows.insert(PhantomRecord("Черновик", String(text.prefix(8192))), at: 0)
                let old = Set(rows.filter { $0.type == "Черновик" }.dropFirst(30).map(\.id))
                rows.removeAll { old.contains($0.id) }
            }, completion: { _ in })
        }
        draft = job
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: job)
    }
}

enum PhantomMedia {
    static func report(_ path: String, image: Bool) -> [String] {
        let url = URL(fileURLWithPath: path)
        guard let input = InputStream(url: url) else { return ["Файл недоступен"] }
        input.open()
        defer { input.close() }
        var hash = SHA256()
        var chunk = [UInt8](repeating: 0, count: 65536)
        while true {
            let n = input.read(&chunk, maxLength: 65536)
            if n < 0 { return ["Ошибка чтения"] }
            if n == 0 { break }
            hash.update(data: Data(chunk.prefix(n)))
        }
        var result = ["SHA-256\n" + hash.finalize().map { String(format: "%02x", $0) }.joined()]
        if image, let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [kCGImageSourceCreateThumbnailFromImageAlways:true, kCGImageSourceCreateThumbnailWithTransform:true, kCGImageSourceThumbnailMaxPixelSize:2048] as CFDictionary),
           let scanner = CIDetector(ofType: CIDetectorTypeQRCode, context: nil) {
            for case let code as CIQRCodeFeature in scanner.features(in: CIImage(cgImage: thumb)) {
                if let payload = code.messageString { result.append("QR\n" + String(payload.prefix(256))); result += PhantomRadar.report(payload, hidden: [], file: "") }
            }
        } else if !image {
            let asset = AVURLAsset(url: url)
            for track in asset.tracks {
                for desc in track.formatDescriptions {
                    let value = CMFormatDescriptionGetMediaSubType(desc as! CMFormatDescription).bigEndian
                    let codec = withUnsafeBytes(of: value) { String(bytes: $0, encoding: .ascii) ?? "" }
                    result.append("\(codec) · \(Int(abs(track.naturalSize.width))) × \(Int(abs(track.naturalSize.height)))")
                }
            }
        }
        return result
    }
}
