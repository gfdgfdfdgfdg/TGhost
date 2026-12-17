import UIKit

private func phantomTime(_ seconds: Int) -> String {
    DateFormatter.localizedString(from: Date(timeIntervalSince1970: TimeInterval(seconds)), dateStyle: .medium, timeStyle: .medium)
}

final class PhantomSheet: UITableViewController, UISearchBarDelegate, UIAdaptivePresentationControllerDelegate {
    private struct Row {
        let title: String
        let detail: String
        let checked: Bool?
        let action: (() -> Void)?
    }
    private var rows = [Row]()
    private weak var session: PhantomSession?
    private var records = [PhantomRecord]()
    private var isVault = false
    private var entries = [PhantomEntry]()
    private var times = [Int]()
    private let timeLabel = UILabel()
    private var query = ""
    private var day: Date?
    private var isJournal = false
    private var onSearch: (() -> Void)?
    private var selection = Set<Int32>()
    private var music = true
    var jump: ((Int32) -> Void)?
    var restore: ((String) -> Void)?
    var security: ((String, Bool?) -> Bool)?
    var retention: ((String?) -> String)?
    var replayCheck: (([Int32]) -> Bool)?

    init(_ title: String, _ session: PhantomSession) {
        self.session = session
        super.init(style: .insetGrouped)
        self.title = title
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.keyboardDismissMode = .onDrag
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 68
    }
    func show() {
        guard let session, session.visible, let anchor = session.presenter(), session.panel?.presentingViewController == nil else { return }
        session.stop()
        let nav = UINavigationController(rootViewController: self)
        nav.modalPresentationStyle = .pageSheet
        session.panel = nav
        anchor.present(nav, animated: true)
        nav.presentationController?.delegate = self
    }
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        session?.panel = nil
    }
    @objc func close() { leave(nil) }
    private func leave(_ after: (() -> Void)?) {
        guard let session else { return }
        session.panel = nil
        navigationController?.dismiss(animated: true) { [weak session] in
            if session?.visible == true { after?() }
        }
    }
    private func add(_ text: String, _ detail: String = "", checked: Bool? = nil, action: (() -> Void)? = nil) {
        rows.append(Row(title: text, detail: detail, checked: checked, action: action))
    }
    private func render() { tableView.reloadData() }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }
    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let row = rows[path.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "entry") ?? UITableViewCell(style: .subtitle, reuseIdentifier: "entry")
        cell.textLabel?.text = row.title
        cell.detailTextLabel?.text = row.detail
        cell.textLabel?.font = .preferredFont(forTextStyle: .body)
        cell.detailTextLabel?.font = .preferredFont(forTextStyle: .footnote)
        for label in [cell.textLabel, cell.detailTextLabel] {
            label?.numberOfLines = 0
            label?.adjustsFontForContentSizeCategory = true
        }
        cell.detailTextLabel?.textColor = .secondaryLabel
        cell.textLabel?.textColor = row.action == nil ? .label : .systemBlue
        cell.selectionStyle = row.action == nil ? .none : .default
        if let checked = row.checked {
            cell.accessoryType = checked ? .checkmark : .none
            cell.accessibilityValue = checked ? "Включено" : "Выключено"
        } else { cell.accessoryType = row.action == nil ? .none : .disclosureIndicator; cell.accessibilityValue = nil }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        rows[path.row].action?()
    }
    private func prompt(_ title: String, message: String? = nil, input: Bool = false, actions: [(String, (String) -> Void)]) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        if input { alert.addTextField { field in field.placeholder = "Текст заметки"; field.autocorrectionType = .no } }
        for (label, block) in actions {
            alert.addAction(UIAlertAction(title: label, style: .default) { [weak alert] _ in block(alert?.textFields?.first?.text ?? "") })
        }
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        present(alert, animated: true)
    }
    func report(_ lines: [String]) {
        rows.removeAll()
        lines.forEach { add($0) }
        render()
    }
    private func go(_ id: Int32) {
        let work = jump
        leave { work?(id) }
    }
    func history(_ entry: PhantomEntry) {
        if let removed = entry.removed { add("Удалено", phantomTime(removed)) }
        for (i, v) in entry.versions.enumerated().reversed() {
            let when = phantomTime(v.at)
            add(v.body.isEmpty ? "Без подписи" : v.body, [when,v.media].filter { !$0.isEmpty }.joined(separator: " · "))
            if i > 0 {
                let previous = entry.versions[i - 1]
                let before = previous.body.split(whereSeparator: { $0.isWhitespace }).prefix(400)
                let after = v.body.split(whereSeparator: { $0.isWhitespace }).prefix(400)
                let delta = Array(after).difference(from: Array(before))
                let minus = delta.removals.reversed().compactMap { if case let .remove(_, word, _) = $0 { return String(word) }; return nil }
                let plus = delta.insertions.compactMap { if case let .insert(_, word, _) = $0 { return String(word) }; return nil }
                if !minus.isEmpty { add("− " + minus.joined(separator: " "), "Убрано") }
                if !plus.isEmpty { add("+ " + plus.joined(separator: " "), "Добавлено") }
                if v.media != previous.media { add("Вложение изменено") }
            }
        }
        if entry.versions.first?.at != entry.sent { add("Часть предыдущих версий недоступна") }
        add("К сообщению") { [weak self] in self?.go(entry.id) }
        render()
    }
    private func search(_ hint: String, change: @escaping () -> Void) {
        let bar = UISearchBar()
        bar.placeholder = hint
        bar.delegate = self
        bar.searchBarStyle = .minimal
        bar.sizeToFit()
        tableView.tableHeaderView = bar
        onSearch = change
    }
    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        query = searchText
        onSearch?()
    }
    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }
    func find(_ messages: [PhantomEntry], journal: Bool) {
        entries = messages.sorted { $0.last > $1.last }
        isJournal = journal
        search("Например, мои фото вчера") { [weak self] in self?.results() }
        results()
    }
    private func results() {
        rows.removeAll()
        add("Фрагмент чата и до 250 сообщений из журнала", "Фильтры можно сочетать. Вчера, сегодня, неделя, мои, от:ID, правки, удалённые, ссылки, файлы, голосовые. Поиск включает доступные версии.")
        if isJournal {
            add(day.map { DateFormatter.localizedString(from: $0, dateStyle: .long, timeStyle: .none) } ?? "Выбрать дату") { [weak self] in self?.pickDay() }
            if day != nil { add("Все даты") { [weak self] in self?.day = nil; self?.tableView.tableFooterView = nil; self?.results() } }
        }
        let count = rows.count
        for item in entries {
            guard item.matches(query), !isJournal || item.changed || item.removed != nil else { continue }
            let events = isJournal ? Array(Set(item.versions.map(\.at).filter { $0 > item.sent } + (item.removed.map { [$0] } ?? []))).sorted(by: >) : [item.last]
            for t in events {
                if let day, !Calendar.current.isDate(day, inSameDayAs: Date(timeIntervalSince1970: Double(t))) { continue }
                let label = t == item.removed ? "Удалено" : (item.changed ? "Правка" : item.kind)
                let body = isJournal ? item.versions.last(where: { $0.at <= t })?.body ?? item.text : item.text
                add(body.isEmpty ? item.kind : String(body.prefix(160)), "\(label) · \(phantomTime(t))") { [weak self] in
                    guard let self, let session = self.session else { return }
                    if !self.isJournal && !item.changed && item.removed == nil { self.go(item.id); return }
                    let sub = PhantomSheet("История сообщения", session)
                    sub.jump = self.jump
                    sub.history(item)
                    self.navigationController?.pushViewController(sub, animated: true)
                }
            }
        }
        if rows.count == count { add("Нет совпадений", "Откройте нужное место переписки. Версии доступны только при включённом сохранении.") }
        render()
    }
    private func pickDay() {
        let picker = UIDatePicker()
        picker.datePickerMode = .date
        picker.date = day ?? Date()
        if #available(iOS 14, *) { picker.preferredDatePickerStyle = .wheels }
        picker.addTarget(self, action: #selector(changeDate(_:)), for: .valueChanged)
        picker.frame = CGRect(x: 0, y: 0, width: tableView.bounds.width, height: 190)
        tableView.tableFooterView = picker
        changeDate(picker)
        tableView.layoutIfNeeded()
        tableView.scrollRectToVisible(picker.frame, animated: true)
    }
    @objc private func changeDate(_ picker: UIDatePicker) { day = picker.date; results() }
    func rewind(_ messages: [PhantomEntry]) {
        entries = messages.sorted { ($0.sent,$0.id) < ($1.sent,$1.id) }
        times = Array(Set(entries.flatMap(\.events))).sorted()
        guard !times.isEmpty else { report(["Нет доступных событий"]); return }
        let slider = UISlider()
        slider.maximumValue = Float(times.count-1)
        slider.value = slider.maximumValue
        slider.accessibilityLabel = "Момент переписки"
        slider.addTarget(self, action: #selector(scrub(_:)), for: .valueChanged)
        let stack = UIStackView(arrangedSubviews: [timeLabel,slider])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.distribution = .fillEqually
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 6,left: 22,bottom: 6,right: 22)
        stack.frame = CGRect(x: 0, y: 0, width: 340, height: 90)
        timeLabel.textAlignment = .center
        tableView.tableHeaderView = stack
        scrub(slider)
    }
    @objc private func scrub(_ slider: UISlider) {
        let at = times[Int(slider.value.rounded())]
        timeLabel.text = phantomTime(at)
        slider.accessibilityValue = timeLabel.text
        rows.removeAll()
        add("По сохранённым событиям", "Фрагмент чата и до 250 сообщений из журнала. Неизвестные версии пропущены.")
        for item in entries.reversed() {
            if let v = item.snapshot(at) {
                add(v.body.isEmpty ? v.media : v.body, (item.mine ? "Я" : "Участник") + " · " + phantomTime(v.at)) { [weak self] in self?.go(item.id) }
            }
        }
        render()
    }

    func preferences() {
        guard let session else { return }
        let store = session.store
        rows.removeAll()
        add("Для этого чата", "Настройки уведомлений и блокировки действуют для всех тем этого чата. Остальные параметры хранятся на устройстве.")
        for (key,label) in [("lock","Блокировать чат"),("push","Скрывать имя и текст в push-уведомлениях, текст в списке чатов"),("alias","Скрыть имя и фото в шапке"),("capture","Закрывать переписку при записи экрана"),("switcher","Закрывать в переключателе приложений"),("wifi","Скрывать шапку в любой сети Wi-Fi"),("night","Скрывать шапку с 23:00 до 07:00"),("links","Проверять ссылки перед переходом"),("files","Предупреждать при открытии документов"),("position","Запоминать место чтения"),("drafts","Копии черновиков на этом устройстве"),("clean","Удалять копии черновиков при выходе")] {
            let shared = key == "lock" || key == "push"
            let state = shared ? security?(key,nil) ?? false : store.flag(key)
            add(label, checked: state) { [weak self, weak session] in
                guard let self, let session else { return }
                let update = { [weak self, weak session] in
                    guard let self, let session else { return }
                    if shared { _ = self.security?(key,!state) } else { store.set(key,!state) }
                    if key == "position" && state { store.set("anchor",nil) }
                    session.configure()
                    self.preferences()
                }
                if key == "lock" { session.authorize(update) } else { update() }
            }
        }
        let delay = store.number("delay")
        add("Отмена отправки текста", delay == 0 ? "Выключено" : "\(delay) с") { [weak self] in
            self?.prompt("Задержка обычного текста", actions: [0,3,5,10,15].map { n in
                (n == 0 ? "Выключить" : "\(n) с", { [weak self] _ in store.set("delay",n); self?.preferences() })
            })
        }
        add("Хранить до 30 копий черновиков", "\(max(1,store.number("days"))) дн. · Очистка при обращении") { [weak self] in
            self?.prompt("Хранение черновиков", actions: [1,7,30].map { n in
                ("\(n) дн.", { [weak self] _ in store.set("days",n); store.access { _ in }; self?.preferences() })
            })
        }
        if let retention {
            let names = ["day":"Сутки","week":"Неделю","month":"Месяц","quarter":"3 месяца","year":"Год","never":"Без ограничения"]
            add("История удалений · все чаты", names[retention(nil)] ?? "По настройкам приложения") { [weak self] in
                self?.prompt("Очистка общей истории", message: "Этот параметр применяется ко всем чатам. Старые записи могут быть удалены.", actions: ["day","week","month","quarter","year","never"].map { key in
                    (names[key]!, { [weak self] _ in _ = retention(key); self?.preferences() })
                })
            }
        }
        render()
    }

    func memory(vault: Bool, save: PhantomRecord? = nil, change: @escaping (inout [PhantomRecord]) -> Void = { _ in }) {
        isVault = vault
        onSearch = nil
        tableView.tableHeaderView = nil
        records = []
        report([vault ? "Подтвердите доступ к сейфу…" : "Чтение с устройства…"])
        session?.store.access(vault: vault, change: { list in
            if let save { list.insert(save, at: 0) }
            change(&list)
        }, completion: { [weak self] result in
            guard let self, self.navigationController?.presentingViewController != nil else { return }
            switch result {
            case let .success(list):
                self.records = list
                self.search("Поиск по записям") { [weak self] in self?.showRecords() }
                self.query = ""
                self.showRecords()
            case let .failure(error):
                self.report(["Не удалось открыть хранилище", error.localizedDescription])
            }
        })
    }
    private func showRecords() {
        rows.removeAll()
        add("Новая заметка", "На устройстве · до 500 записей и 24 МБ. Корзина очищается при обращении через 7 дней.") { [weak self] in
            self?.note(nil)
        }
        let count = rows.count
        for record in records where query.isEmpty || record.text.localizedCaseInsensitiveContains(query) {
            let when = phantomTime(Int(record.date.timeIntervalSince1970))
            add(String(record.text.prefix(140)), "\(record.trashed == nil ? record.type : "Корзина") · \(when)") { [weak self] in self?.recordActions(record) }
        }
        if rows.count == count { add("Здесь пока нет записей", "Зажмите сообщение, чтобы добавить его сюда.") }
        if !records.isEmpty {
            add("Очистить хранилище") { [weak self] in
                self?.prompt("Удалить все записи без восстановления?", actions: [("Удалить", { [weak self] _ in
                    guard let self else { return }
                    self.memory(vault: self.isVault, change: { $0.removeAll() })
                })])
            }
        }
        render()
    }
    func note(_ id: Int32?) {
        prompt("Личная заметка", input: true, actions: [("Сохранить", { [weak self] text in
            guard let self, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self.memory(vault: self.isVault, save: PhantomRecord("Заметка", String(text.prefix(8192)), message: id))
        })])
    }
    private func recordActions(_ item: PhantomRecord) {
        var actions: [(String,(String)->Void)] = []
        if item.trashed == nil {
            if let id = item.message { actions.append(("К сообщению",{ [weak self] _ in self?.go(id) })) }
            if item.type == "Черновик" {
                actions.append(("Вернуть в поле ввода",{ [weak self] _ in
                    guard let self else { return }
                    let callback = self.restore
                    self.leave { callback?(item.text) }
                }))
            }
            if let data = item.file {
                actions.append(("Экспортировать файл",{ [weak self] _ in self?.share(data) }))
            }
        }
        actions.append((item.trashed == nil ? "В корзину" : "Восстановить",{ [weak self] _ in
            guard let self else { return }
            self.memory(vault: self.isVault, change: { list in
                if let i = list.firstIndex(where: { $0.id == item.id }) { list[i].trashed = item.trashed == nil ? Date() : nil }
            })
        }))
        if item.trashed != nil {
            actions.append(("Удалить навсегда",{ [weak self] _ in
                guard let self else { return }
                self.memory(vault: self.isVault, change: { list in list.removeAll { $0.id == item.id } })
            }))
        }
        prompt(item.type, message: item.text, actions: actions)
    }
    private func share(_ object: Any, clean: @escaping () -> Void = {}) {
        let sheet = UIActivityViewController(activityItems: [object], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        sheet.completionWithItemsHandler = { _,_,_,_ in clean() }
        present(sheet, animated: true)
    }
    func replay(_ messages: [PhantomEntry]) {
        entries = messages.filter { $0.removed == nil && !$0.current.body.isEmpty }.sorted { ($0.sent,$0.id) < ($1.sent,$1.id) }
        selection.removeAll()
        preview()
    }
    private func preview() {
        rows.removeAll()
        let chosen = entries.filter { selection.contains($0.id) }
        let lines = PhantomReplay.lines(chosen)
        add("Выберите до 12 реплик", "Только текст, 9:16. Убраны аватары и имена отправителей. Проверьте текст самостоятельно, в нём могут остаться личные данные.")
        add("Музыка", checked: music) { [weak self] in self?.music.toggle(); self?.preview() }
        if !lines.isEmpty {
            add("Создать MP4 · \(lines.count)") { [weak self] in
                guard let self, self.replayCheck?(chosen.map(\.id)) == true else { self?.report(["Переписка изменилась. Выберите реплики заново."]); return }
                let ids = chosen.map(\.id)
                self.report(["Подготовка видео…"])
                PhantomReplay.export(lines, sound: self.music) { [weak self] url in
                    let clean = { if let url { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) } }
                    guard let self, self.view.window != nil, self.session?.visible == true, self.replayCheck?(ids) == true else { clean(); self?.report(["Экспорт прерван"]); return }
                    guard let url else { self.report(["Ошибка создания видео"]); return }
                    self.preview()
                    self.share(url, clean: clean)
                }
            }
        }
        for item in entries.reversed() {
            let label = item.mine ? "Я" : "Собеседник"
            add(String(PhantomMask.scrub(item.text).prefix(120)), label + " · " + phantomTime(item.sent), checked: selection.contains(item.id)) { [weak self] in
                guard let self else { return }
                if self.selection.contains(item.id) { self.selection.remove(item.id) }
                else if self.selection.count < 12 { self.selection.insert(item.id) }
                else { self.prompt("Можно выбрать до 12 сообщений", actions: []); return }
                self.preview()
            }
        }
        if entries.isEmpty { add("Нет подходящих текстовых сообщений") }
        render()
    }
}
