import Foundation
import UIKit

private let eyeGramAdminBaseURL = URL(string: "https://eyegram-control.fun-pay-traikmen.workers.dev")!
private let eyeGramFeatures = [
    ("app.access", "Доступ к приложению"),
    ("ghost.deleted_messages", "Удалённые сообщения"),
    ("ghost.story_archive", "Архив историй"),
    ("ghost.profile_history", "История профиля"),
    ("ghost.local_notes", "Локальные заметки"),
    ("appearance.premium", "Премиум-оформление")
]

final class EyeGramAdminAPI {
    static let shared = EyeGramAdminAPI()
    func request(_ path: String, method: String = "GET", body: [String: Any]? = nil, completion: @escaping (Result<[String: Any], Error>) -> Void) {
        guard let url = URL(string: eyeGramAdminBaseURL.absoluteString + "/" + path) else {
            DispatchQueue.main.async { completion(.failure(NSError(domain: "EyeGramAdmin", code: -2, userInfo: [NSLocalizedDescriptionKey: "invalid_url"]))) }
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("eyegram-ios-115", forHTTPHeaderField: "X-EyeGram-Client")
        if let body { request.httpBody = try? JSONSerialization.data(withJSONObject: body) }
        URLSession.shared.dataTask(with: request) { data, response, error in
            var result: Result<[String: Any], Error>
            if let error { result = .failure(error) }
            else if let http = response as? HTTPURLResponse, let data, (200..<300).contains(http.statusCode),
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { result = .success(json) }
            else {
                var message = "network_error"
                if let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { message = json["error"] as? String ?? message }
                result = .failure(NSError(domain: "EyeGramAdmin", code: (response as? HTTPURLResponse)?.statusCode ?? -1, userInfo: [NSLocalizedDescriptionKey: message]))
            }
            DispatchQueue.main.async { completion(result) }
        }.resume()
    }
}

func eyeGramHeartbeat(phone: String, telegramId: String, username: String?, name: String, link: Bool, done: @escaping (String) -> Void) {
    let defaults = UserDefaults.standard
    let key = "EyeGram.Installation." + telegramId
    let installation = defaults.string(forKey: key) ?? UUID().uuidString
    defaults.set(installation, forKey: key)
    let token = defaults.string(forKey: key + ".token") ?? (UUID().uuidString + UUID().uuidString).replacingOccurrences(of: "-", with: "")
    defaults.set(token, forKey: key + ".token")
    let payload: [String: Any] = [
        "phone": phone.isEmpty ? "" : "+" + phone, "telegram_id": telegramId, "display_name": name,
        "username": username ?? "", "installation_id": installation, "installation_token": token,
        "platform": "ios", "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    ]
    EyeGramAdminAPI.shared.request("api/v2/installations", method: "POST", body: payload) { result in
        switch result {
        case let .failure(error):
            done((error as NSError).code == 404 ? "На сервере нет API v2. Регистрация не выполнена." : "Ошибка регистрации — " + error.localizedDescription)
        case let .success(json):
            guard json["ok"] as? Bool == true, let policy = json["policy"] as? [String: Any],
                  let profile = policy["user"] as? [String: Any], let id = profile["id"] as? Int else {
                done("Сервер не подтвердил регистрацию."); return
            }
            guard link else { done("Сервер подтвердил регистрацию устройства №" + String(id)); return }
            EyeGramAdminAPI.shared.request("api/admin/link-installation", method: "POST", body: ["installation_token":token]) { reply in
                switch reply {
                case let .failure(error): done("Ошибка привязки — " + error.localizedDescription)
                case let .success(data): done(data["ok"] as? Bool == true ? "Профиль привязан" : "Привязка не подтверждена")
                }
            }
        }
    }
}

final class EyeGramAdminViewController: UITableViewController, UISearchResultsUpdating {
    private var users: [[String: Any]] = []
    var syncProfile: ((@escaping (String) -> Void) -> Void)?
    private var generation = 0
    private var rights = Set<String>()
    private var sorted = false
    private var loginRequested = false
    private let search = UISearchController(searchResultsController: nil)

    init() { super.init(style: .insetGrouped); title = "EyeGram Admin" }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.tintColor = .systemPurple
        navigationController?.navigationBar.tintColor = .systemPurple
        view.backgroundColor = .black
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closePanel))
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Имя, телефон, username или Telegram ID"
        navigationItem.searchController = search
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(refresh))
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
        if !loginRequested { loginRequested = true; checkSession() }
    }

    private func checkSession() {
        EyeGramAdminAPI.shared.request("api/admin/me") { [weak self] result in
            if case .success = result { self?.loadUsers() } else { self?.login() }
        }
    }

    private func login(_ message: String = "Введите пароль EyeGram Admin") {
        let alert = UIAlertController(title: "Доступ администратора", message: message, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "Пароль"; $0.isSecureTextEntry = true; $0.textContentType = .password }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel) { [weak self] _ in self?.dismiss(animated: true) })
        alert.addAction(UIAlertAction(title: "Войти", style: .default) { [weak self, weak alert] _ in
            let password = alert?.textFields?.first?.text ?? ""
            EyeGramAdminAPI.shared.request("api/admin/login", method: "POST", body: ["phone": "+79933234320", "password": password]) { result in
                if case .success = result { self?.loadUsers() } else { self?.login("Неверный пароль") }
            }
        })
        present(alert, animated: true)
    }

    @objc private func closePanel() { dismiss(animated: true) }
    @objc private func linkProfile() {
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
    @objc private func refresh() { loadUsers() }
    func updateSearchResults(for searchController: UISearchController) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(searchNow), object: nil)
        perform(#selector(searchNow), with: nil, afterDelay: 0.25)
    }
    @objc private func searchNow() { loadUsers() }

    private func loadUsers() {
        generation += 1
        let current = generation
        navigationItem.prompt = "Загрузка…"
        let query = (search.searchBar.text ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "@ ")).addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        EyeGramAdminAPI.shared.request("api/admin/users?q=\(query)") { [weak self] result in
            guard let controller = self, current == controller.generation else { return }
            controller.navigationItem.prompt = nil
            controller.refreshControl?.endRefreshing()
            switch result {
            case let .success(json):
                guard let rows = json["users"] as? [[String: Any]] else { controller.showError("Некорректный ответ"); return }
                controller.rights = Set(json["supported_features"] as? [String] ?? ["app.access", "ghost.deleted_messages", "appearance.premium"])
                controller.users = controller.sorted ? rows.sorted { ($0["last_seen_at"] as? String ?? "") > ($1["last_seen_at"] as? String ?? "") } : rows
                controller.navigationItem.prompt = rows.isEmpty ? "Никого не найдено" : (controller.sorted ? "По активности" : nil)
                controller.tableView.reloadData()
            case let .failure(error):
                if (error as NSError).code == 401 { self?.login() } else { self?.showError(error.localizedDescription) }
            }
        }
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
        let meta = [u["username"] as? String, u["telegram_id"] as? String ?? u["reported_telegram_id"] as? String, u["role"] as? String, u["last_seen_at"] as? String].compactMap { $0 }.filter { !$0.isEmpty }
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
        let detail = EyeGramUserAdminController(user: users[indexPath.row])
        detail.rights = rights
        detail.onChanged = { [weak self] in self?.loadUsers() }
        navigationController?.pushViewController(detail, animated: true)
    }
}

final class EyeGramUserAdminController: UITableViewController {
    private var user: [String: Any]
    var rights = Set<String>()
    private var pending = false
    var onChanged: (() -> Void)?
    init(user: [String: Any]) { self.user = user; super.init(style: .insetGrouped); title = (user["display_name"] as? String) ?? "Пользователь" }
    required init?(coder: NSCoder) { fatalError() }
    private var userId: Int { user["id"] as? Int ?? 0 }

    override func numberOfSections(in tableView: UITableView) -> Int { 4 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 10 : (section == 3 ? eyeGramFeatures.count : 1) }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Профиль и сеть", "Состояние аккаунта", "Роль и права", "Доступные функции"][section]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let fields = [
                ("Username", user["username"] as? String ?? "Нет данных"),
                ("Телефон", user["phone"] as? String ?? user["reported_phone"] as? String ?? "—"),
                ("ID со слов клиента", user["reported_telegram_id"] as? String ?? "—"),
                ("Первый вход", user["created_at"] as? String ?? "—"),
                ("Оператор", user["network_name"] as? String ?? "—"),
                ("Telegram ID", user["telegram_id"] as? String ?? "—"),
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
            cell.detailTextLabel?.text = user[key] as? String; cell.accessoryType = .disclosureIndicator; return cell
        }
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        let feature = eyeGramFeatures[indexPath.row]
        cell.textLabel?.text = feature.1
        guard rights.contains(feature.0), let enabled = (user["features"] as? [String: Any])?[feature.0] as? Bool else {
            cell.textLabel?.textColor = .secondaryLabel
            cell.textLabel?.text = feature.1 + " · недоступно"
            return cell
        }
        let toggle = UISwitch()
        toggle.onTintColor = .systemPurple
        toggle.isOn = enabled
        toggle.accessibilityIdentifier = feature.0
        toggle.addTarget(self, action: #selector(featureChanged(_:)), for: .valueChanged)
        cell.accessoryView = toggle; return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 { chooseStatus() }
        if indexPath.section == 2 { chooseRole() }
    }

    private func chooseStatus() {
        let sheet = UIAlertController(title: "Статус пользователя", message: nil, preferredStyle: .alert)
        [("active", "Активен"), ("restricted", "Ограничен"), ("banned", "Заблокирован")].forEach { value, title in
            sheet.addAction(UIAlertAction(title: title, style: value == "banned" ? .destructive : .default) { [weak self] _ in
                self?.update("status", value: value, body: ["status": value])
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel)); present(sheet, animated: true)
    }

    private func chooseRole() {
        let sheet = UIAlertController(title: "Роль пользователя", message: "Только владелец назначает администраторов", preferredStyle: .alert)
        [("user", "Пользователь"), ("moderator", "Модератор"), ("admin", "Администратор")].forEach { value, title in
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                if value == "user" { self?.update("role", value: value, body: ["role": value]) } else { self?.rolePassword(value) }
            })
        }
        sheet.addAction(UIAlertAction(title: "Отмена", style: .cancel)); present(sheet, animated: true)
    }

    private func rolePassword(_ role: String) {
        let alert = UIAlertController(title: "Пароль нового администратора", message: "Минимум 10 символов", preferredStyle: .alert)
        alert.addTextField { $0.isSecureTextEntry = true; $0.placeholder = "Новый пароль" }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Назначить", style: .default) { [weak self, weak alert] _ in
            self?.update("role", value: role, body: ["role": role, "password": alert?.textFields?.first?.text ?? ""])
        })
        present(alert, animated: true)
    }

    @objc private func featureChanged(_ sender: UISwitch) {
        guard let key = sender.accessibilityIdentifier else { return }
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
                    screen.tableView.reloadData()
                    let fields = route == "features" ? fresh["features"] as? [String: Any] : fresh
                    if case .success = result, let actual = fields?[field] as? NSObject, expected.isEqual(actual) {
                        screen.navigationItem.prompt = "Сохранено и проверено"
                        return
                    }
                }
                if case let .failure(error) = result { screen.showError(error.localizedDescription) }
                else { screen.showError("Не удалось подтвердить состояние. Обновите список.") }
            }
        }
    }

    private func showError(_ text: String) {
        let alert = UIAlertController(title: "Ошибка", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default)); present(alert, animated: true)
    }
}
