import Foundation
import CryptoKit
import SwiftUI
import UIKit
import GGCore
import Security
import AccountContext
import TelegramCore
import Postbox
import GGHooks

private enum EyeGramInstallation {
    private static let lock = NSLock()
    private static func valid(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }

    // Preserve both UUID and the original case of the legacy token. Never rotate on read errors.
    static func read(_ key: String, create: Bool) -> (id: String, token: String)? {
        lock.lock()
        defer { lock.unlock() }
        let defaults = UserDefaults.standard
        let oldKey = key + ".token"
        let old = defaults.string(forKey: oldKey)
        var saved = defaults.string(forKey: key)
        // UserDefaults is wiped on uninstall. Recover the exact account's most
        // recent installation from this app's non-syncing Keychain before enrolling.
        if saved == nil && old == nil {
            let prefix = key + "."
            let search: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "EyeGram.Installation.v1",
                kSecAttrSynchronizable as String: false,
                kSecReturnAttributes as String: true,
                kSecMatchLimit as String: kSecMatchLimitAll
            ]
            var result: CFTypeRef?
            let status = SecItemCopyMatching(search as CFDictionary, &result)
            if status == errSecSuccess {
                guard let rows = result as? [[String: Any]] else { return nil }
                var newest = Date.distantPast
                for row in rows {
                    guard let account = row[kSecAttrAccount as String] as? String,
                          account.hasPrefix(prefix) else { continue }
                    let candidate = String(account.dropFirst(prefix.count))
                    guard UUID(uuidString: candidate) != nil,
                          let date = row[kSecAttrCreationDate as String] as? Date else { return nil }
                    if date > newest {
                        newest = date
                        saved = candidate
                    }
                }
            } else if status != errSecItemNotFound {
                return nil
            }
        }
        guard saved != nil || (create && old == nil) else { return nil }
        let id = saved ?? UUID().uuidString
        guard UUID(uuidString: id) != nil else { return nil }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "EyeGram.Installation.v1",
            kSecAttrAccount as String: key + "." + id,
            kSecAttrSynchronizable as String: false
        ]
        func lookup() -> (OSStatus, String?) {
            var request = query
            request[kSecReturnData as String] = true
            request[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: CFTypeRef?
            let status = SecItemCopyMatching(request as CFDictionary, &result)
            guard let data = result as? Data else { return (status, nil) }
            return (status, String(data: data, encoding: .utf8))
        }
        var (status, value) = lookup()
        if status == errSecItemNotFound {
            guard saved == nil || old != nil else { return nil }
            let candidate = old ?? (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
            guard valid(candidate) else { return nil }
            var item = query
            item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            item[kSecValueData as String] = Data(candidate.utf8)
            let inserted = SecItemAdd(item as CFDictionary, nil)
            guard inserted == errSecSuccess || inserted == errSecDuplicateItem else { return nil }
            (status, value) = lookup()
            guard value == candidate else { return nil }
        }
        guard status == errSecSuccess, let token = value, valid(token), old == nil || old == token else { return nil }
        if defaults.string(forKey: key) == nil { defaults.set(id, forKey: key) }
        if old != nil { defaults.removeObject(forKey: oldKey) }
        return (id, token)
    }
}

private let eyeGramAdminBaseURL = URL(string: "https://eyegram-control.fun-pay-traikmen.workers.dev")!
private let eyeGramFeatures = [
    ("app.access", "Доступ к приложению"),
    ("ghost.deleted_messages", "Удалённые сообщения"),
    ("badge.admin", "Бейдж «Админ»"),
    ("badge.moderator", "Бейдж «Модератор»"),
    ("badge.support", "Финансовая поддержка"),
    ("badge.developer", "Бейдж разработчика"),
    ("badge.early", "Бейдж раннего пользователя"),
    ("eyegram.premium", "EyeGram Premium"),
    ("appearance.premium", "Премиум-оформление")
]

final class EyeGramAdminAPI {
    static let shared = EyeGramAdminAPI()
    static let access = EyeGramAdminAPI()
    static let invalidated = Notification.Name("EyeGramAdminSessionInvalidated")
    private var session = URLSession(configuration: .ephemeral)
    func reset() {
        session.invalidateAndCancel()
        session = URLSession(configuration: .ephemeral)
        if self === EyeGramAdminAPI.shared { NotificationCenter.default.post(name: EyeGramAdminAPI.invalidated, object: nil) }
    }
    func request(_ path: String, method: String = "GET", body: [String: Any]? = nil, bearer: String? = nil, completion: @escaping (Result<[String: Any], Error>) -> Void) {
        guard let url = URL(string: eyeGramAdminBaseURL.absoluteString + "/" + path) else {
            DispatchQueue.main.async { completion(.failure(NSError(domain: "EyeGramAdmin", code: -2, userInfo: [NSLocalizedDescriptionKey: "invalid_url"]))) }
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("eyegram-ios-120", forHTTPHeaderField: "X-EyeGram-Client")
        if let body { request.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        if let token = bearer { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        let activeSession = session
        activeSession.dataTask(with: request) { data, response, error in
            var result: Result<[String: Any], Error>
            if let error { result = .failure(error) }
            else if let http = response as? HTTPURLResponse, let data, (200..<300).contains(http.statusCode),
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { result = .success(json) }
            else {
                var message = "network_error"
                if let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    message = json["error"] as? String ?? message
                    if let seconds = json["retry_after"] as? Int, message == "too_many_attempts" {
                        message = "Слишком много попыток. Повторите вход через " + String(seconds) + " с."
                    }
                }
                result = .failure(NSError(domain: "EyeGramAdmin", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: message]))
            }
            let reply = result
            DispatchQueue.main.async { guard self.session === activeSession else { return }
                if path.hasPrefix("api/admin/"), path != "api/admin/login", path != "api/admin/me",
                   (response as? HTTPURLResponse)?.statusCode == 401 {
                    self.reset()
                    return
                }
                completion(reply) }
        }.resume()
    }
}

func eyeGramHeartbeat(phone: String, telegramId: String, username: String?, name: String, link: Bool, done: @escaping (String) -> Void) {
    let defaults = UserDefaults.standard
    let key = "EyeGram.Installation." + telegramId
    guard let credential = EyeGramInstallation.read(key, create: true) else {
        done("Не удалось открыть связку ключей. Разблокируйте устройство и повторите попытку.")
        return
    }
    let installation = credential.id, token = credential.token
    var payload: [String: Any] = [
        "phone": phone.isEmpty ? "" : "+" + phone, "telegram_id": telegramId, "display_name": name,
        "username": username ?? "", "installation_id": installation, "installation_token": token,
        "platform": "ios", "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    ]
    if name.isEmpty && username == nil { payload.removeValue(forKey: "username") }
    EyeGramAdminAPI.access.request("api/v2/installations", method: "POST", body: payload) { result in
        switch result {
        case let .failure(error):
            done((error as NSError).code == 404 ? "На сервере нет API v2. Регистрация не выполнена." : "Ошибка регистрации — " + error.localizedDescription)
        case let .success(json):
            guard json["ok"] as? Bool == true, let policy = json["policy"] as? [String: Any],
                  let profile = policy["user"] as? [String: Any], let id = profile["id"] as? Int else {
                done("Сервер не подтвердил регистрацию."); return
            }
            defaults.set(id, forKey: key + ".receipt")
            guard link else {
                let received = (profile["phone"] as? String) ?? (profile["reported_phone"] as? String) ?? ""
                let storedId = (profile["telegram_id"] as? String) ?? (profile["reported_telegram_id"] as? String)
                let idText = storedId == telegramId ? "ID сохранён." : "ID не подтверждён сервером."
                let phoneText = phone.isEmpty ? "Телефон пока недоступен." : (received == "+" + phone ? "Телефон сохранён." : "Телефон не подтверждён сервером.")
                done("Карточка №" + String(id) + ". " + idText + " " + phoneText)
                return
            }
            EyeGramAdminAPI.shared.request("api/admin/link-installation", method: "POST", body: ["installation_token":token]) { reply in
                switch reply {
                case let .failure(error): done("Ошибка привязки — " + error.localizedDescription)
                case let .success(data):
                    if let linked = data["user_id"] as? Int, data["ok"] as? Bool == true {
                        defaults.set(linked, forKey: key + ".receipt")
                        done("Профиль привязан · №" + String(linked))
                    } else { done("Привязка не подтверждена") }
                }
            }
        }
    }
}

final class EyeGramAdminViewController: UITableViewController, UISearchResultsUpdating {
    private var users: [[String: Any]] = []
    var ownerPhone: String?
    var accountId = ""
    var syncProfile: ((@escaping (String) -> Void) -> Void)?
    private var generation = 0
    private var rights = Set<String>()
    private var sorted = false
    private var authenticated = false
    private var isOwner = false
    private var pageOffset = 0
    private var loginRequested = false
    private let search = UISearchController(searchResultsController: nil)

    init() { super.init(style: .insetGrouped); title = "EyeGram Admin" }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(self, selector: #selector(sessionEnded), name: EyeGramAdminAPI.invalidated, object: nil)
        overrideUserInterfaceStyle = .dark
        view.tintColor = .systemPurple
        navigationController?.navigationBar.tintColor = .systemPurple
        view.backgroundColor = .black
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closePanel))
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Имя, телефон, username или Telegram ID"
        navigationItem.searchController = search
        navigationItem.leftBarButtonItems = [navigationItem.leftBarButtonItem, UIBarButtonItem(image: UIImage(systemName: "rectangle.portrait.and.arrow.right"), style: .plain, target: self, action: #selector(signOut))].compactMap { $0 }
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(image: UIImage(systemName: "person.crop.circle.badge.plus"), style: .plain, target: self, action: #selector(linkProfile)),
            UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(refresh)),
            UIBarButtonItem(image: UIImage(systemName: "arrow.up.arrow.down"), style: .plain, target: self, action: #selector(sortList))
        ]
        refreshControl = UIRefreshControl()
        refreshControl?.addTarget(self, action: #selector(refresh), for: .valueChanged)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard EyeGramAccess.shared.isCurrent(accountId) else { sessionEnded(); return }
        if !loginRequested { loginRequested = true; checkSession() }
    }

    private func didAuthenticate(_ reply: [String: Any]) {
        guard EyeGramAccess.shared.isCurrent(accountId) else { sessionEnded(); return }
        authenticated = true
        let overview = UIButton(type: .system)
        overview.setTitle("Статистика · Объявления · Журнал", for: .normal)
        overview.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 46)
        overview.addTarget(self, action: #selector(openOverview), for: .touchUpInside)
        tableView.tableHeaderView = overview
        isOwner = reply["is_owner"] as? Bool == true
        if isOwner {
            UserDefaults.standard.set(true, forKey: "EyeGram.OwnerMenu." + accountId)
            UserDefaults.standard.set(true, forKey: "EyeGram.Admin." + accountId)
            eyeGramRefreshMenu()
        }
        if !isOwner {
            navigationItem.rightBarButtonItems = navigationItem.rightBarButtonItems?.filter { $0.action != #selector(linkProfile) }
        }
        loadUsers()
    }

    private func checkSession() {
        EyeGramAdminAPI.shared.request("api/admin/me") { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(reply): self.didAuthenticate(reply)
            case let .failure(error):
                self.refreshControl?.endRefreshing()
                if (error as NSError).code == 401 { self.login() }
                else { self.showError(error.localizedDescription) }
            }
        }
    }

    private func login(_ message: String = "Введите пароль EyeGram Admin") {
        let alert = UIAlertController(title: "Доступ администратора", message: message, preferredStyle: .alert)
        if ownerPhone == nil && UserDefaults.standard.bool(forKey: "EyeGram.OwnerMenu." + accountId) { ownerPhone = "" }
        if let phone = ownerPhone {
            alert.addTextField {
                $0.placeholder = "Телефон с кодом страны"
                $0.keyboardType = .phonePad
                $0.textContentType = .telephoneNumber
                $0.text = phone
            }
        }
        alert.addTextField { $0.placeholder = "Пароль"; $0.isSecureTextEntry = true; $0.textContentType = .password }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { [weak self] _ in self?.dismiss(animated: true) })
        alert.addAction(UIAlertAction(title: "Войти", style: .default) { [weak self, weak alert] _ in
            guard let panel = self, EyeGramAccess.shared.isCurrent(panel.accountId) else { return }
            let password = alert?.textFields?.last?.text ?? ""
            var body: [String: Any] = ["password": password]
            if panel.ownerPhone != nil {
                let phone = alert?.textFields?.first?.text?.filter { $0.isNumber } ?? ""
                guard (7...15).contains(phone.count) else { panel.login("Введите телефон с кодом страны."); return }
                panel.ownerPhone = phone
                body["phone"] = "+" + phone
            } else {
                let key = "EyeGram.Installation." + panel.accountId
                guard !panel.accountId.isEmpty, let token = EyeGramInstallation.read(key, create: false)?.token else {
                    panel.showError("Регистрация устройства не завершена. Откройте EyeGram повторно.")
                    return
                }
                body["installation_token"] = token
            }
            EyeGramAdminAPI.shared.request("api/admin/login", method: "POST", body: body) { result in
                switch result {
                case let .success(reply): panel.didAuthenticate(reply)
                case let .failure(error):
                    if (error as NSError).code == 401 { panel.login(panel.ownerPhone == nil ? "Проверьте пароль и права этого устройства." : "Проверьте телефон и пароль.") }
                    else { panel.login(error.localizedDescription) }
                }
            }
        })
        present(alert, animated: true)
    }

    @objc private func sessionEnded() {
        authenticated = false
        generation += 1
        users.removeAll()
        tableView.reloadData()
        navigationController?.view.isHidden = true
        navigationController?.presentingViewController?.dismiss(animated: false)
    }

    @objc private func signOut() {
        guard authenticated else { return }
        EyeGramAdminAPI.shared.request("api/admin/logout", method: "POST") { [weak self] result in
            if case let .success(data) = result, data["ok"] as? Bool == true {
                EyeGramAdminAPI.shared.reset()
            } else { self?.showError("Сервер не подтвердил выход. Повторите попытку.") }
        }
    }

    @objc private func closePanel() { dismiss(animated: true) }
    @objc private func linkProfile() {
        guard authenticated, isOwner, EyeGramAccess.shared.isCurrent(accountId) else { return }
        let alert = UIAlertController(title: "Привязать мой профиль?", message: "Ваша карточка администратора получит имя, username, ID, телефон, IP, геоданные и время обращения.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Привязать", style: .default) { [weak self] _ in
            self?.syncProfile? { [weak self] message in
                self?.loadUsers()
                self?.showError(message)
            }
        })
        present(alert, animated: true)
    }

    @objc private func sortList() { sorted.toggle(); loadUsers() }
    @objc private func refresh() { if authenticated { loadUsers() } else { checkSession() } }
    func updateSearchResults(for searchController: UISearchController) {
        generation += 1
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(searchNow), object: nil)
        perform(#selector(searchNow), with: nil, afterDelay: 0.25)
    }
    @objc private func searchNow() { pageOffset = 0; loadUsers() }

    private func loadUsers() {
        guard authenticated, EyeGramAccess.shared.isCurrent(accountId) else { return }
        tableView.tableFooterView?.isUserInteractionEnabled = false
        generation += 1
        let current = generation
        navigationItem.prompt = "Загрузка…"
        let query = (search.searchBar.text ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        users.removeAll()
        tableView.reloadData()
        EyeGramAdminAPI.shared.request("api/admin/users?q=\(query)&offset=\(pageOffset)") { [weak self] result in
            guard let controller = self, current == controller.generation else { return }
            controller.navigationItem.prompt = nil
            controller.refreshControl?.endRefreshing()
            controller.tableView.tableFooterView?.isUserInteractionEnabled = true
            switch result {
            case let .success(json):
                guard let rows = json["users"] as? [[String: Any]] else { controller.showError("Некорректный ответ"); return }
                controller.setPages(hasNext: json["truncated"] as? Bool == true)
                controller.rights = Set(json["supported_features"] as? [String] ?? [])
                controller.users = controller.sorted ? rows.sorted { ($0["last_seen_at"] as? String ?? "") > ($1["last_seen_at"] as? String ?? "") } : rows
                controller.navigationItem.prompt = rows.isEmpty ? "Никого не найдено" : (controller.sorted ? "По активности" : nil)
                controller.tableView.reloadData()
            case let .failure(error):
                controller.users.removeAll()
                controller.tableView.reloadData()
                controller.showError(error.localizedDescription)
            }
        }
    }

    @objc private func previousPage() { pageOffset = max(0, pageOffset - 200); loadUsers() }
    @objc private func nextPage() { pageOffset += 200; loadUsers() }
    private func setPages(hasNext: Bool) {
        let back = UIButton(type: .system), next = UIButton(type: .system)
        back.setTitle("Назад", for: .normal)
        next.setTitle("Далее", for: .normal)
        back.isEnabled = pageOffset > 0
        next.isEnabled = hasNext
        back.addTarget(self, action: #selector(previousPage), for: .touchUpInside)
        next.addTarget(self, action: #selector(nextPage), for: .touchUpInside)
        let controls = UIStackView(arrangedSubviews: [back, next])
        controls.distribution = .fillEqually
        controls.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 52)
        tableView.tableFooterView = hasNext || pageOffset > 0 ? controls : nil
    }

    private func showError(_ text: String) {
        let alert = UIAlertController(title: "EyeGram Admin", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default)); present(alert, animated: true)
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 1 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { users.count }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? { "Пользователи — \(users.count)" }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        "IP и география фиксируются Cloudflare только при обращении EyeGram к серверу."
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let u = users[indexPath.row]
        cell.textLabel?.text = (u["display_name"] as? String) ?? (u["username"] as? String).map { "@\($0)" } ?? (u["phone"] as? String) ?? "Пользователь"
        let location = [u["country"] as? String, u["city"] as? String].compactMap { $0 }.joined(separator: ", ")
        cell.detailTextLabel?.text = "\(u["last_ip"] as? String ?? "IP ещё не получен") • \(location.isEmpty ? "геолокация неизвестна" : location) • \(u["status"] as? String ?? "active")"
        let number = "№" + String(u["id"] as? Int ?? 0)
        let contact = (u["phone"] as? String) ?? (u["reported_phone"] as? String)
        let parts: [String?] = [number, contact, u["username"] as? String, u["telegram_id"] as? String ?? u["reported_telegram_id"] as? String, u["role"] as? String, u["last_seen_at"] as? String]
        let meta = parts.compactMap { $0 }.filter { !$0.isEmpty }
        cell.detailTextLabel?.text = meta.joined(separator: " · ") + "\n" + (cell.detailTextLabel?.text ?? "")
        cell.detailTextLabel?.numberOfLines = 0
        cell.backgroundColor = UIColor(white: 0.09, alpha: 1)
        cell.accessoryType = .disclosureIndicator
        let admin = u["role"] as? String == "admin"
        cell.imageView?.image = UIImage(systemName: admin ? "checkmark.shield.fill" : "person.crop.circle")
        cell.imageView?.tintColor = admin ? .systemPurple : .systemBlue
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard authenticated, users.indices.contains(indexPath.row) else { return }
        let detail = EyeGramUserAdminController(user: users[indexPath.row])
        detail.chaosOwner = isOwner
        detail.rights = rights
        let selected = users[indexPath.row]
        detail.canChangeStatus = selected["can_change_status"] as? Bool ?? false
        detail.canAssignRole = selected["can_assign_role"] as? Bool ?? isOwner
        detail.canChangeRole = selected["can_change_role"] as? Bool ?? false
        detail.canChangeFeatures = selected["can_change_features"] as? Bool ?? false
        detail.onChanged = { [weak self] in self?.loadUsers() }
        navigationController?.pushViewController(detail, animated: true)
    }
}

final class EyeGramUserAdminController: UITableViewController {
    private var user: [String: Any]
    var rights = Set<String>()
    var chaosOwner = false
    override func viewDidLoad() {
        super.viewDidLoad()
        if chaosOwner && user["role"] as? String == "admin" {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title:"CHAOS",style:.plain,target:self,action:#selector(approveChaos))
        }
    }

    @objc private func approveChaos() {
        guard chaosOwner else { return }
        let dialog = UIAlertController(title:"Привязка CHAOS ENGINE",
            message:"Сверьте Telegram ID администратора EyeGram №" + String(userId) + " по его профилю. Введите ID вручную. Это разрешит администратору оформлять именно этот профиль.",
            preferredStyle:.alert)
        dialog.addTextField { field in field.placeholder = "Telegram User ID"; field.keyboardType = .numberPad }
        dialog.addAction(UIAlertAction(title:"Отмена",style:.cancel))
        dialog.addAction(UIAlertAction(title:"Подтвердить",style:.default) { [weak self,weak dialog] _ in
            guard let self = self,let tid = dialog?.textFields?.first?.text,!tid.isEmpty else { return }
            EyeGramAdminAPI.shared.request("api/admin/chaos/approve",method:"POST",
                body:["userId":self.userId,"telegramId":tid]) { [weak self] result in
                let msg:String
                switch result {
                case .success: msg = "Telegram ID привязан."
                case .failure: msg = "Не удалось привязать ID. Проверьте роль, синхронизацию профиля и занятость номера."
                }
                let alert = UIAlertController(title:"CHAOS ENGINE",message:msg,preferredStyle:.alert)
                alert.addAction(UIAlertAction(title:"Готово",style:.default))
                self?.present(alert,animated:true)
            }
        })
        present(dialog,animated:true)
    }
    var canChangeStatus = false
    var canAssignRole = false
    var canChangeRole = false
    var canChangeFeatures = false
    private var pending = false
    var onChanged: (() -> Void)?
    init(user: [String: Any]) { self.user = user; super.init(style: .insetGrouped); title = (user["display_name"] as? String) ?? "Пользователь" }
    required init?(coder: NSCoder) { fatalError() }
    private var userId: Int { user["id"] as? Int ?? 0 }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard section == 3 else { return nil }
        if !canChangeFeatures {
            switch user["protection"] as? String {
            case "owner": return "Карточка владельца защищена."
            case "self": return "Изменять собственные права нельзя."
            default: return "Нет права менять функции. Проверьте роль в панели и версию сервера."
            }
        }
        let note = "Одновременно действует один выбранный бейдж. Смена бейджа не меняет права. Без выбора значок соответствует роли."
        if user["status"] as? String != "active" || (user["features"] as? [String: Any])?["app.access"] as? Bool != true {
            return "Настройки сохранятся. Для полного доступа установите статус «Активен» и включите доступ к приложению. " + note
        }
        return note
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 4 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 11 : (section == 3 ? eyeGramFeatures.count : 1) }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Профиль и сеть", "Состояние аккаунта", "Роль и права", "Доступные функции"][section]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let reported = user["reported_telegram_id"] as? String
            let verified = user["telegram_id"] as? String
            let number = (user["phone"] as? String) ?? (user["reported_phone"] as? String)
            let fields = [
                ("Username", user["username"] as? String ?? "Нет данных"),
                ("Телефон", number ?? "Не передан"),
                ("Карточка EyeGram", "№" + String(userId)),
                ("Первый вход", user["created_at"] as? String ?? "—"),
                ("Сборка EyeGram", user["app_build"] as? String ?? "Нет данных"),
                ("Оператор", user["network_name"] as? String ?? "—"),
                (verified == nil ? "Telegram ID (из приложения)" : "Telegram ID", verified ?? reported ?? "Не передан"),
                ("IP-адрес", user["last_ip"] as? String ?? "—"),
                ("Страна / город", [user["country"], user["city"]].compactMap { $0 as? String }.joined(separator: ", ")),
                ("Регион / сеть", [user["region"], user["colo"]].compactMap { $0 as? String }.joined(separator: " / ")),
                ("Последняя активность", user["last_seen_at"] as? String ?? "—")
            ]
            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
            cell.textLabel?.text = fields[indexPath.row].0; cell.detailTextLabel?.text = fields[indexPath.row].1.isEmpty ? "—" : fields[indexPath.row].1
            cell.detailTextLabel?.adjustsFontSizeToFitWidth = true; return cell
        }
        if indexPath.section < 3 {
            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)
            let key = indexPath.section == 1 ? "status" : "role"
            cell.textLabel?.text = indexPath.section == 1 ? "Статус" : "Роль"
            let editable = indexPath.section == 1 ? canChangeStatus : canChangeRole
            cell.detailTextLabel?.text = user[key] as? String
            cell.accessoryType = editable ? .disclosureIndicator : .none
            cell.selectionStyle = editable ? .default : .none
            return cell
        }
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let feature = eyeGramFeatures[indexPath.row]
        cell.textLabel?.text = feature.1
        let values = (user["configured_features"] ?? user["features"]) as? [String: Any]
        guard rights.contains(feature.0), let enabled = values?[feature.0] as? Bool else {
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.text = feature.1 + " · недоступно"
            return cell
        }
        let toggle = UISwitch()
        toggle.isEnabled = canChangeFeatures && !pending
        toggle.onTintColor = .systemPurple
        cell.selectionStyle = .none
        toggle.isOn = enabled
        toggle.accessibilityIdentifier = feature.0
        toggle.addTarget(self, action: #selector(featureChanged(_:)), for: .valueChanged)
        cell.accessoryView = toggle; return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 && canChangeStatus { chooseStatus() }
        if indexPath.section == 2 && canChangeRole { chooseRole() }
    }

    private func chooseStatus() {
        let sheet = UIAlertController(title: "Статус пользователя", message: "Ограничение отключает сохранение удалённых сообщений и оформление. Блокировка закрывает интерфейс EyeGram с версии 116.", preferredStyle: .alert)
        [("active", "Активен"), ("restricted", "Ограничен"), ("banned", "Заблокирован")].forEach { value, title in
            sheet.addAction(UIAlertAction(title: title, style: value == "banned" ? .destructive : .default) { [weak self] _ in
                self?.update("status", value: value, body: ["status": value])
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel)); present(sheet, animated: true)
    }

    private func chooseRole() {
        if !canAssignRole {
            let confirm = UIAlertController(title: "Снять права с карточки №" + String(userId) + "?", message: "Пользователь потеряет доступ к панели на всех устройствах.", preferredStyle: .alert)
            confirm.addAction(UIAlertAction(title: "Отмена", style: .cancel))
            confirm.addAction(UIAlertAction(title: "Снять права", style: .destructive) { [weak self] _ in
                self?.update("role", value: "user", body: ["role": "user"])
            })
            present(confirm, animated: true)
            return
        }
        let sheet = UIAlertController(title: "Роль пользователя", message: "Сначала активируйте аккаунт и разрешите доступ. Назначение доступно владельцу.", preferredStyle: .alert)
        [("user", "Пользователь"), ("moderator", "Модератор"), ("admin", "Администратор")].forEach { value, title in
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                if value == "user" { self?.update("role", value: value, body: ["role": value]) } else { self?.rolePassword(value) }
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel)); present(sheet, animated: true)
    }

    private func rolePassword(_ role: String) {
        let alert = UIAlertController(title: "Доступ к карточке №" + String(userId), message: "Сверьте номер карточки с пользователем. Для входа нужны это устройство и отдельный пароль от 10 до 256 символов.", preferredStyle: .alert)
        alert.addTextField { $0.isSecureTextEntry = true; $0.placeholder = "Новый пароль" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Назначить", style: .default) { [weak self, weak alert] _ in
            let password = alert?.textFields?.first?.text ?? ""
            guard password.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count >= 10, password.utf16.count <= 256 else { self?.showError("Длина пароля от 10 до 256 символов."); return }
            self?.update("role", value: role, body: ["role": role, "password": password])
        })
        present(alert, animated: true)
    }

    @objc private func featureChanged(_ sender: UISwitch) {
        guard canChangeFeatures, !pending, let key = sender.accessibilityIdentifier else { return }
        let desired = sender.isOn
        sender.setOn(!desired, animated: true)
        let alert = UIAlertController(title: desired ? "Разрешить функцию?" : "Ограничить доступ?", message: eyeGramFeatures.first(where: { $0.0 == key })?.1, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Применить", style: desired ? .default : .destructive) { [weak self] _ in
            self?.save("features", field: key, expected: NSNumber(value: desired), body: ["features": [key: desired]])
        })
        present(alert, animated: true)
    }

    private func update(_ key: String, value: String, body: [String: Any]) {
        save(key, field: key, expected: value as NSString, body: body)
    }

    private func save(_ route: String, field: String, expected: NSObject, body: [String: Any]) {
        guard !pending, userId > 0 else { return }
        pending = true
        navigationItem.prompt = "Проверяем изменения…"
        tableView.isUserInteractionEnabled = false
        let path = "api/admin/users/\(userId)"
        EyeGramAdminAPI.shared.request(path + "/" + route, method: "PATCH", body: body) { [weak self] result in
            guard let controller = self else { return }
            controller.onChanged?()
            EyeGramAdminAPI.shared.request(path) { [weak self] read in
                guard let screen = self else { return }
                screen.pending = false
                screen.tableView.isUserInteractionEnabled = true
                screen.navigationItem.prompt = "Сохранение не подтверждено"
                if case let .success(json) = read, let fresh = json["user"] as? [String: Any], fresh["id"] as? Int == screen.userId {
                    screen.user = fresh
                    if !screen.canAssignRole && fresh["role"] as? String == "user" { screen.canChangeRole = false }
                    screen.tableView.reloadData()
                    let fields = route == "features" ? (fresh["configured_features"] ?? fresh["features"]) as? [String: Any] : fresh
                    if case .success = result, let actual = fields?[field] as? NSObject, expected.isEqual(actual) {
                        let build = Int(fresh["app_build"] as? String ?? "") ?? 0
                        screen.navigationItem.prompt = build < 116 ? "Сохранено · нужен клиент 116+" : "Сохранено на сервере"
                        return
                    }
                }
                if case let .failure(error) = result {
                    let messages = ["restore_access_first":"Сначала снимите блокировку, выберите «Активен» и разрешите доступ к приложению.",
                                    "phone_or_password_required":"Сервер ещё не поддерживает вход без телефона.",
                                    "installation_required":"У этой записи нет привязанного устройства. Сверьте номер карточки с пользователем.",
                                    "invalid_admin_password":"Укажите пароль от 10 до 256 символов.",
                                    "phone_already_assigned":"Номер уже принадлежит другой записи. Проверьте карточку.",
                                    "owner_required":"Изменять роли может только владелец."]
                    screen.showError(messages[error.localizedDescription] ?? error.localizedDescription)
                }
                else { screen.showError("Не удалось подтвердить состояние. Обновите список.") }
            }
        }
    }

    private func showError(_ text: String) {
        let alert = UIAlertController(title: "Ошибка", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default)); present(alert, animated: true)
    }
}

@MainActor
public final class EyeGramAccess: NSObject {
    private var lastActivity: TimeInterval?
    public static let shared = EyeGramAccess()
    private var id = ""
    private var generation = 0
    private var busy = false
    private var timer: Timer?
    private var cover: UIWindow?
    private weak var host: UIWindow?
    private let status = UILabel()
    private var validUntil: TimeInterval = 0
    private var openEvent: String? = UUID().uuidString
    private var locked = false
    private override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(newVisitSession), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(background), name: UIApplication.willResignActiveNotification, object: nil)
    }

    func isCurrent(_ account: String) -> Bool { !id.isEmpty && id == account }

    // Recovery entry independent of Telegram's first profile snapshot.
    // Only server authentication can grant access to the panel.
    private static let registerOwnerLogin: Void = {
        GGMenuRegistry.register(GGMenuRow(
            id: "eyegram.premium", section: GGMenuSectionID("eyegram.sync"), order: 0,
            title: { "Оформление EyeGram" }, subtitle: { "Живые профили, Premium и видимость" },
            icon: .system("sparkles"),
            kind: .action({ menu in
                let account = String(menu.context.account.peerId.id._internalGetInt64Value())
                DispatchQueue.main.async {
                    guard EyeGramAccess.shared.isCurrent(account) else { return }
                    menu.presentNative(UIHostingController(rootView: EyeGramStudio(account: account)))
                }
            })
        ))
        GGMenuRegistry.register(GGMenuRow(
            id: "eyegram.owner.login", section: GGMenuSectionID("eyegram.sync"), order: 100,
            title: { "Вход владельца EyeGram Admin" },
            subtitle: { "Телефон и пароль администратора" },
            icon: .system("lock.shield"),
            kind: .action({ menuContext in
                let context = menuContext.context
                let admin = EyeGramAdminViewController()
                admin.accountId = String(context.account.peerId.id._internalGetInt64Value())
                admin.ownerPhone = ""
                admin.syncProfile = { done in
                    DispatchQueue.main.async { eyeGramSyncProfile(context: context, link: true, done: done) }
                }
                let native = UINavigationController(rootViewController: admin)
                native.modalPresentationStyle = .pageSheet
                menuContext.presentNative(native)
            })
        ))
    }()

    public func activate(_ account: String?, window: UIWindow?) {
        _ = Self.registerOwnerLogin
        generation += 1
        busy = false
        timer?.invalidate()
        cover?.isHidden = true
        cover = nil
        host = window
        if id != (account ?? "") { newVisitSession() }
        id = account ?? ""
        lastActivity = nil
        defer { NotificationCenter.default.post(name: Notification.Name("EyeGram.BadgeChanged"), object: nil) }
        EyeGramAdminAPI.access.reset()
        EyeGramAdminAPI.shared.reset()
        validUntil = 0
        locked = false
        EyeGramFeaturePolicy.set(deleted: false, appearance: false)
        guard !id.isEmpty else { return }
        show("Проверка доступа…")
        foreground()
    }

    @objc private func background() {
        lastActivity = nil
        timer?.invalidate()
        timer = nil
    }

    @objc private func foreground() {
        guard !id.isEmpty else { return }
        timer?.invalidate()
        timer = Timer.scheduledTimer(timeInterval: 15, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        if ProcessInfo.processInfo.systemUptime >= validUntil { show(locked ? "Доступ к EyeGram закрыт" : "Проверка доступа…") }
        tick()
    }

    @objc private func tick() {
        guard !id.isEmpty, !busy else { return }
        if locked && cover == nil { show("Доступ к EyeGram закрыт") }
        if !locked && ProcessInfo.processInfo.systemUptime >= validUntil { show("Проверка доступа…") }
        if UIApplication.shared.applicationState == .active && !locked {
            let now = ProcessInfo.processInfo.systemUptime
            let day = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
            let prefix = "EyeGram.Installation." + id
            let store = UserDefaults.standard
            if store.double(forKey: prefix + ".day") != day {
                store.set(day, forKey: prefix + ".day")
                store.set(0, forKey: prefix + ".time")
            } else if let previous = lastActivity {
                store.set(store.double(forKey: prefix + ".time") + min(30,max(0,now-previous)), forKey: prefix + ".time")
            }
            lastActivity = now
        }
        busy = true
        let requestGeneration = generation
        let defaults = UserDefaults.standard
        let key = "EyeGram.Installation." + id
        guard let credential = EyeGramInstallation.read(key, create: true) else {
            busy = false
            if ProcessInfo.processInfo.systemUptime >= validUntil { show("Связка ключей недоступна. Разблокируйте устройство и повторите попытку.") }
            return
        }
        let device = credential.id, token = credential.token
        let hidden = defaults.bool(forKey: key + ".hide")
        let style = defaults.string(forKey: key + ".style") ?? "plain"
        let info: [String: Any] = ["badge_key": hidden ? "" : Self.badgeKey(id),
                                   "badge_hidden": hidden, "profile_style": style, "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "120",
                                   "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""]
        let finish: (Result<[String: Any], Error>) -> Void = { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.busy = false
            guard case let .success(reply) = result, reply["ok"] as? Bool == true,
                  let policy = reply["policy"] as? [String: Any], policy["version"] as? Int == 2,
                  let user = policy["user"] as? [String: Any],
                  let flags = policy["features"] as? [String: Any],
                  let access = flags["app.access"] as? Bool, let blocked = policy["blocked"] as? Bool else {
                if ProcessInfo.processInfo.systemUptime >= self.validUntil {
                    self.show(self.locked ? "Доступ к EyeGram закрыт" : "Не удалось проверить доступ. Проверьте интернет.")
                }
                return
            }
            if let receipt = user["id"] as? Int { defaults.set(receipt, forKey: key + ".receipt") }
            self.locked = !access || blocked || user["status"] as? String == "banned"
            let firstCheck = self.validUntil == 0
            self.validUntil = ProcessInfo.processInfo.systemUptime + 90

            let full = !self.locked && user["status"] as? String == "active"
            let premium = full && flags["eyegram.premium"] as? Bool == true && flags["appearance.premium"] as? Bool == true
            let profile = reply["profile"] as? [String: Any]
            let synced = profile?["synced"] as? Bool == true
            let badge = profile?["badge"] as? String ?? "member"
            let changed = defaults.bool(forKey: key + ".premium") != premium ||
                defaults.string(forKey: key + ".badge") != badge ||
                defaults.string(forKey: key + ".applied") != style || defaults.bool(forKey: key + ".hidden") != hidden
            defaults.set(premium, forKey: key + ".premium")
            defaults.set(synced, forKey: key + ".synced")
            defaults.set(badge, forKey: key + ".badge")
            if synced {
                defaults.set(style, forKey: key + ".applied")
                defaults.set(hidden, forKey: key + ".hidden")
            }
            if defaults.bool(forKey: key + ".hide") != hidden || (defaults.string(forKey: key + ".style") ?? "plain") != style {
                DispatchQueue.main.async { [weak self] in self?.tick() }
            }
            defaults.set(user["created_at"] as? String, forKey: key + ".date")
            if let notice = reply["notice"] as? [String: Any] {
                defaults.set(notice["text"] as? String, forKey: key + ".news")
                defaults.set(notice["build"] as? Int ?? 0, forKey: key + ".build")
            }
            if firstCheck || changed { NotificationCenter.default.post(name: Notification.Name("EyeGram.BadgeChanged"), object: nil) }
            NotificationCenter.default.post(name: Notification.Name("EyeGram.Studio"), object: nil)
            EyeGramFeaturePolicy.set(deleted: full && flags["ghost.deleted_messages"] as? Bool == true,
                                     appearance: full && flags["appearance.premium"] as? Bool == true)
            let role = user["role"] as? String ?? "user"
            if full { self.reportOpen(role) }
            let elevated = full && (role == "admin" || role == "moderator")
            let roleKey = "EyeGram.Admin." + self.id
            let ownerKey = "EyeGram.OwnerMenu." + self.id
            if elevated, let owner = reply["owner_login"] as? Bool, defaults.bool(forKey: ownerKey) != owner {
                defaults.set(owner, forKey: ownerKey)
                eyeGramRefreshMenu()
            }
            let previousRole = defaults.string(forKey: roleKey + ".role")
            if elevated && previousRole != nil && previousRole != role { EyeGramAdminAPI.shared.reset() }
            defaults.set(role, forKey: roleKey + ".role")
            // A menu hint never authorizes a request. An unlinked owner may have a user installation.
            let visible = elevated || (full && defaults.bool(forKey: ownerKey))
            if !elevated && (previousRole == "admin" || previousRole == "moderator" || (!full && defaults.bool(forKey: roleKey))) {
                EyeGramAdminAPI.shared.reset()
            }
            if defaults.bool(forKey: roleKey) != visible {
                defaults.set(visible, forKey: roleKey)
                eyeGramRefreshMenu()
            }
            if self.locked {
                self.show("Доступ к EyeGram закрыт администратором")
            } else {
                self.cover?.isHidden = true
                self.cover = nil
            }
        }
        EyeGramAdminAPI.access.request("api/v2/heartbeat", method: "POST", body: info, bearer: token) { [weak self] response in
            guard self?.generation == requestGeneration else { return }
            if case let .failure(error) = response, (error as NSError).code == 401 {
                var record = info
                record["installation_id"] = device
                record["installation_token"] = token
                EyeGramAdminAPI.access.request("api/v2/installations", method: "POST", body: record, completion: finish)
            } else { finish(response) }
        }
    }

    @objc private func retry() { tick() }

    private func show(_ message: String) {
        status.text = message
        guard cover == nil else { return }
        guard let scene = host?.windowScene else { return }
        let overlay = UIWindow(windowScene: scene)
        let root = UIViewController()
        root.view.backgroundColor = .black
        status.textColor = .white
        status.numberOfLines = 0
        status.font = .preferredFont(forTextStyle: .headline)
        status.textAlignment = .center
        let button = UIButton(type: .system)
        button.setTitle("Проверить снова", for: .normal)
        button.tintColor = .systemPurple
        button.addTarget(self, action: #selector(retry), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [status, button])
        stack.axis = .vertical
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: root.view.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: root.view.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: root.view.trailingAnchor, constant: -32)
        ])
        host?.endEditing(true)
        overlay.rootViewController = root
        overlay.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 100)
        cover = overlay
        overlay.isHidden = false
    }
}

extension EyeGramAccess {
    private static func badgeKey(_ value: String) -> String {
        SHA256.hash(data: Data(("EyeGram.profile.v1:" + value).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    public func readBadge(account: String, peer: String, finish: @escaping (String?, String, [String:Any]?) -> Void) {
        if account == peer && isCurrent(account) && !locked && validUntil > ProcessInfo.processInfo.systemUptime {
            let d = UserDefaults.standard
            let key = "EyeGram.Installation." + account
            let badge = d.bool(forKey: key + ".hide") ? nil : d.string(forKey: key + ".badge")
            let style = d.bool(forKey: key + ".premium") ? d.string(forKey: key + ".style") : nil
            let visible = !d.bool(forKey:key + ".hide")
            finish(badge, style ?? "plain", nil)
            if visible {
                giftCall(account,body:["action":"current"]) { json in
                    guard let json = json else { return }
                    finish(json["badge"] as? String ?? badge, style ?? "plain", json["gift"] as? [String:Any])
                }
            }
            return
        }
        guard isCurrent(account), !locked,
              let token = EyeGramInstallation.read("EyeGram.Installation." + account, create: false)?.token else { return }
        let current = generation
        EyeGramAdminAPI.access.request("api/v2/badges/read", method: "POST",
            body: ["key": Self.badgeKey(peer)], bearer: token) { [weak self] reply in
            guard let self = self, self.generation == current, self.isCurrent(account) else { return }
            if case let .success(value) = reply { finish(value["badge"] as? String, value["style"] as? String ?? "plain", value["gift"] as? [String:Any]) }
        }
    }
}

extension EyeGramAccess {
    fileprivate func applyStudio(_ account: String, style: String, hidden: Bool) {
        guard isCurrent(account), !locked else { return }
        let key = "EyeGram.Installation." + account
        UserDefaults.standard.set(style, forKey: key + ".style")
        UserDefaults.standard.set(hidden, forKey: key + ".hide")
        UserDefaults.standard.set(false, forKey: key + ".synced")
        NotificationCenter.default.post(name: Notification.Name("EyeGram.BadgeChanged"), object: nil)
        tick()
    }
}

private struct EyeGramStudio: SwiftUI.View {
    let account: String
    @Environment(\.presentationMode) private var presentation
    @State private var style = "plain"
    @State private var hidden = false
    @State private var premium = false
    @State private var pending = false
    @State private var bulletin = ""
    @State private var build = 0
    @State private var minutes = 0
    @State private var identity = ""
    private let themes = ["plain", "aurora", "sunset", "ocean"]
    private let names = ["Классика", "Северное сияние", "Закат", "Океан"]
    private let palettes: [[Color]] = [[.gray,.blue],[.purple,.blue,.green],[.orange,.pink,.purple],[.blue,Color(red:0,green:0.8,blue:0.85),.blue]]

    private func refresh(_ initial: Bool) {
        let d = UserDefaults.standard
        let key = "EyeGram.Installation." + account
        if initial {
            style = d.string(forKey: key + ".style") ?? "plain"
            hidden = d.bool(forKey: key + ".hide")
        }
        premium = d.bool(forKey: key + ".premium")
        pending = !d.bool(forKey: key + ".synced") || d.bool(forKey: key + ".hidden") != hidden || (d.string(forKey: key + ".applied") ?? "plain") != style
        minutes = d.integer(forKey: key + ".time") / 60
        let number = d.integer(forKey: key + ".receipt")
        let date = String((d.string(forKey: key + ".date") ?? "").prefix(10))
        identity = number > 0 ? "EyeGram ID  " + String(number) + (date.isEmpty ? "" : "  ·  с " + date) : "Регистрация устройства"
        bulletin = d.string(forKey: key + ".news") ?? ""
        build = d.integer(forKey: key + ".build")
    }

    var body: some SwiftUI.View {
        NavigationView {
            List {
                Section(header: Text("Мой профиль Telegram")) {
                    Text("Чтобы закрепить подарок, откройте «Мой профиль» и нажмите на значок рядом с аватаром.").font(.footnote)
                    Text(premium ? "EyeGram Premium активен" : "Стандартный доступ")
                    Text(identity).font(.footnote)
                    Text("Сегодня в EyeGram • " + String(minutes) + " мин").font(.footnote)
                }
                if UserDefaults.standard.string(forKey:"EyeGram.Admin." + account + ".role") == "user" {
                    ActivityPreference(account:account)
                }
                ChaosSettings(account:account)
                Section(header: Text("Оформление профиля")) {
                    ForEach(0..<4, id: \.self) { i in
                        Button(action: {
                            if i != 0 && hidden { return }
                            style = self.themes[i]
                            save()
                        }) {
                            HStack {
                                Circle().stroke(LinearGradient(gradient: Gradient(colors: self.palettes[i]), startPoint: .leading, endPoint: .trailing), lineWidth: 4).frame(width: 28, height: 28).padding(6)
                                Text(self.names[i]).foregroundColor(.primary)
                                Spacer()
                                if i > 0 && !premium { Image(systemName: "lock.fill") }
                                else if style == themes[i] { Image(systemName: "checkmark") }
                            }
                        }.disabled(i > 0 && (!premium || hidden))
                    }
                    Text(premium ? "Для цветной темы отключите «Скрыть бейдж и оформление»." : "Доступ к темам выдаёт администратор EyeGram.").font(.footnote)
                }
                Section(header: Text("Видимость")) {
                    Toggle("Скрыть бейдж, подарок и тему", isOn: Binding(get: { hidden }, set: { hidden = $0; save() }))
                    Text("Публикация CHAOS ENGINE управляется отдельно. Для поиска оформления сервер получает хеши ID профилей.").font(.footnote)
                    if pending { Text("Ожидаем подтверждения сервера").font(.footnote) }
                }
                Section(header: Text("Новости и обновления")) {
                    if !bulletin.isEmpty { Text(bulletin) }
                    let current = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "120"
                    Text("Установлена сборка " + current)
                    if build > (Int(current) ?? 0) { Text("Доступна сборка " + String(build)).foregroundColor(.blue) }
                }
            }.listStyle(GroupedListStyle()).navigationBarTitle("Оформление EyeGram", displayMode: .inline)
            .navigationBarItems(trailing: Button("Готово") { presentation.wrappedValue.dismiss() })
        }.navigationViewStyle(StackNavigationViewStyle())
        .onAppear { refresh(true) }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("EyeGram.Studio"))) { _ in
            DispatchQueue.main.async {
                if EyeGramAccess.shared.isCurrent(account) { refresh(false) } else { presentation.wrappedValue.dismiss() }
            }
        }
    }

    private func save() {
        pending = true
        DispatchQueue.main.async { EyeGramAccess.shared.applyStudio(account, style: style, hidden: hidden) }
    }
}

extension EyeGramAdminViewController {
    @objc private func openOverview() {
        guard authenticated, EyeGramAccess.shared.isCurrent(accountId) else { return }
        EyeGramAdminAPI.shared.request("api/admin/overview") { [weak self] result in
            guard let self = self, self.authenticated, EyeGramAccess.shared.isCurrent(self.accountId) else { return }
            guard case let .success(data) = result, let stats = data["stats"] as? [String: Int] else {
                self.showOverviewText("Не удалось получить статистику."); return
            }
            let notice = data["notice"] as? [String: Any]
            let text = notice?["text"] as? String ?? ""
            let build = notice?["build"] as? Int ?? 0
            let summary = "Сутки  \(stats["day"] ?? 0)   ·   7 дней  \(stats["week"] ?? 0)   ·   30 дней  \(stats["month"] ?? 0)"
            let panel = UIAlertController(title: "Активные установки", message: summary, preferredStyle: .alert)
            if self.isOwner {
                panel.addTextField { $0.text = text; $0.placeholder = "Объявление до 400 символов" }
                panel.addTextField { $0.text = String(build); $0.keyboardType = .numberPad; $0.placeholder = "Номер доступной сборки" }
                panel.addAction(UIAlertAction(title: "Опубликовать", style: .default) { [weak self, weak panel] _ in
                    guard let self = self, self.authenticated, self.isOwner, EyeGramAccess.shared.isCurrent(self.accountId),
                          let fields = panel?.textFields else { return }
                    guard let number = Int(fields[1].text ?? ""), (0...999999).contains(number), (fields[0].text ?? "").utf16.count <= 400 else {
                        self.showOverviewText("Проверьте номер сборки и длину объявления."); return
                    }
                    EyeGramAdminAPI.shared.request("api/admin/overview", method: "PATCH", body: ["text": fields[0].text ?? "", "build": number]) { [weak self] reply in
                        if case .success = reply { self?.showOverviewText("Объявление сохранено.") }
                        else { self?.showOverviewText("Публикация не удалась.") }
                    }
                })
            }
            panel.addAction(UIAlertAction(title: "Журнал действий", style: .default) { [weak self] _ in
                EyeGramAdminAPI.shared.request("api/admin/audit") { [weak self] reply in
                    guard case let .success(data) = reply, let events = data["events"] as? [[String: Any]] else {
                        self?.showOverviewText("Журнал недоступен."); return
                    }
                    let rows = events.prefix(20).map { event in
                        let date = event["created_at"] as? String ?? ""
                        let action = event["action"] as? String ?? ""
                        return date + "  " + action
                    }
                    self?.showOverviewText(rows.isEmpty ? "Журнал пуст" : rows.joined(separator: "\n"))
                }
            })
            panel.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
            self.present(panel, animated: true)
        }
    }

    private func showOverviewText(_ text: String) {
        guard authenticated, EyeGramAccess.shared.isCurrent(accountId) else { return }
        let a = UIAlertController(title: "EyeGram", message: text, preferredStyle: .alert)
        a.addAction(UIAlertAction(title: "OK", style: .default))
        present(a, animated: true)
    }
}

// Keep one event ID through retries. No history is persisted on the phone.
extension EyeGramAccess {
    fileprivate func activity(_ account: String, _ action: String, peer: String = "", event: String = UUID().uuidString,
                              completion: @escaping ([String:Any]?) -> Void = { _ in }) {
        guard isCurrent(account), !locked, validUntil > ProcessInfo.processInfo.systemUptime,
              let token = EyeGramInstallation.read("EyeGram.Installation." + account, create: false)?.token else { completion(nil); return }
        let epoch = generation
        let body = ["action":action,"event":event,"subject":Self.badgeKey(account),"key":Self.badgeKey(peer)]
        EyeGramAdminAPI.access.request("api/v2/activity",method:"POST",body:body,bearer:token) { [weak self] result in
            guard let self = self, self.generation == epoch, self.isCurrent(account), !self.locked,
                  case let .success(data) = result else { completion(nil); return }
            completion(data)
        }
    }
    @objc fileprivate func newVisitSession() { openEvent = UUID().uuidString }
    fileprivate func reportOpen(_ role:String) {
        guard role == "user", UIApplication.shared.applicationState == .active else { return }
        let prefs = UserDefaults.standard
        if prefs.bool(forKey:"EyeGram.Erase." + id) {
            let key = "EyeGram.Erase." + id
            activity(id,"erase") { if $0?["ok"] as? Bool == true { prefs.removeObject(forKey:key) } }
        } else if prefs.bool(forKey:"EyeGram.ShareVisits." + id), let event = openEvent {
            activity(id,"open",event:event) { [weak self] data in
                if data?["ok"] as? Bool == true && self?.openEvent == event { self?.openEvent = nil }
            }
        }
    }
}
private struct ActivityPreference: SwiftUI.View {
    let account: String
    @State private var enabled = false
    var body: some SwiftUI.View {
        Section(header: Text("История активности"),footer: Text("Администраторы EyeGram увидят время входов за 48 часов и число открытий своего профиля за сутки. Передаются хеши ID. Отключение отправит запрос на удаление истории.")) {
            Toggle("Делиться активностью",isOn:Binding(get:{ self.enabled },set:{ value in
                self.enabled = value
                UserDefaults.standard.set(value,forKey:"EyeGram.ShareVisits." + self.account)
                if !value { UserDefaults.standard.set(true,forKey:"EyeGram.Erase." + self.account) }
                EyeGramAccess.shared.reportOpen("user")
            }))
        }.onAppear { self.enabled = UserDefaults.standard.bool(forKey:"EyeGram.ShareVisits." + self.account) }
    }
}
