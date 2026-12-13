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
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("eyegram-ios-110", forHTTPHeaderField: "X-EyeGram-Client")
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

func eyeGramHeartbeat(phone: String) {
    let key = "EyeGram.InstallationId"
    let installationId = UserDefaults.standard.string(forKey: key) ?? UUID().uuidString
    UserDefaults.standard.set(installationId, forKey: key)
    EyeGramAdminAPI.shared.request("api/v1/heartbeat", method: "POST", body: [
        "phone": phone.hasPrefix("+") ? phone : "+" + phone,
        "installation_id": installationId,
        "platform": "ios",
        "app_version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
        "build": Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""
    ]) { _ in }
}

final class EyeGramAdminViewController: UITableViewController, UISearchResultsUpdating {
    private var users: [[String: Any]] = []
    private var loginRequested = false
    private let search = UISearchController(searchResultsController: nil)

    init() { super.init(style: .insetGrouped); title = "EyeGram Admin" }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closePanel))
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        search.searchBar.placeholder = "Телефон, username или Telegram ID"
        navigationItem.searchController = search
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .refresh, target: self, action: #selector(refresh))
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
    @objc private func refresh() { loadUsers() }
    func updateSearchResults(for searchController: UISearchController) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(searchNow), object: nil)
        perform(#selector(searchNow), with: nil, afterDelay: 0.25)
    }
    @objc private func searchNow() { loadUsers() }

    private func loadUsers() {
        let query = (search.searchBar.text ?? "").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        EyeGramAdminAPI.shared.request("api/admin/users?q=\(query)") { [weak self] result in
            self?.refreshControl?.endRefreshing()
            switch result {
            case let .success(json): self?.users = json["users"] as? [[String: Any]] ?? []; self?.tableView.reloadData()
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
        cell.detailTextLabel?.numberOfLines = 2
        cell.accessoryType = .disclosureIndicator
        let admin = u["role"] as? String == "admin"
        cell.imageView?.image = UIImage(systemName: admin ? "checkmark.shield.fill" : "person.crop.circle")
        cell.imageView?.tintColor = admin ? .systemPurple : .systemBlue
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let detail = EyeGramUserAdminController(user: users[indexPath.row])
        detail.onChanged = { [weak self] in self?.loadUsers() }
        navigationController?.pushViewController(detail, animated: true)
    }
}

final class EyeGramUserAdminController: UITableViewController {
    private var user: [String: Any]
    var onChanged: (() -> Void)?
    init(user: [String: Any]) { self.user = user; super.init(style: .insetGrouped); title = (user["display_name"] as? String) ?? "Пользователь" }
    required init?(coder: NSCoder) { fatalError() }
    private var userId: Int { user["id"] as? Int ?? 0 }

    override func numberOfSections(in tableView: UITableView) -> Int { 4 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { section == 0 ? 6 : (section == 3 ? eyeGramFeatures.count : 1) }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["Профиль и сеть", "Состояние аккаунта", "Роль и права", "Доступные функции"][section]
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if indexPath.section == 0 {
            let fields = [
                ("Телефон", user["phone"] as? String ?? "—"),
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
        let toggle = UISwitch()
        toggle.isOn = (user["features"] as? [String: Any])?[feature.0] as? Bool ?? true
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
        let sheet = UIAlertController(title: "Роль пользователя", message: "Только владелец назначает администраторов", preferredStyle: .actionSheet)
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
        EyeGramAdminAPI.shared.request("api/admin/users/\(userId)/features", method: "PATCH", body: ["features": [key: sender.isOn]]) { [weak self, weak sender] result in
            switch result {
            case let .success(json):
                if let policy = json["policy"] as? [String: Any], let features = policy["features"] as? [String: Any] { self?.user["features"] = features }
                self?.onChanged?()
            case let .failure(error): sender?.setOn(!(sender?.isOn ?? false), animated: true); self?.showError(error.localizedDescription)
            }
        }
    }

    private func update(_ key: String, value: String, body: [String: Any]) {
        EyeGramAdminAPI.shared.request("api/admin/users/\(userId)/\(key)", method: "PATCH", body: body) { [weak self] result in
            switch result {
            case .success: self?.user[key] = value; self?.tableView.reloadData(); self?.onChanged?()
            case let .failure(error): self?.showError(error.localizedDescription)
            }
        }
    }

    private func showError(_ text: String) {
        let alert = UIAlertController(title: "Ошибка", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default)); present(alert, animated: true)
    }
}
