import Foundation
import CryptoKit

struct PhantomMoment: Equatable {
    let at: Int
    let body: String
    let media: String
}

struct PhantomEntry {
    let id: Int32
    let sender: Int64
    let mine: Bool
    let sent: Int
    let removed: Int?
    let versions: [PhantomMoment]
    let kind: String
    var details: [String]
    var targets: [String]
    var current: PhantomMoment { versions.last! }
    var changed: Bool { versions.count > 1 || current.at > sent }
    var events: [Int] { [sent] + versions.map(\.at) + (removed.map { [$0] } ?? []) }
    var last: Int { removed ?? current.at }
    var text: String { current.body.isEmpty ? current.media : current.body }
    func snapshot(_ at: Int) -> PhantomMoment? {
        guard sent <= at, removed.map({ at < $0 }) ?? true else { return nil }
        return versions.last { $0.at <= at }
    }
    func matches(_ input: String, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        if input.isEmpty { return true }
        let start = calendar.startOfDay(for: now)
        let query = input.lowercased().split(whereSeparator: { $0.isWhitespace })
        let corpus = (versions.map { $0.body + " " + $0.media } + targets + [kind]).joined(separator: " ")
        for word in query {
            switch word {
            case "мои", "от:я", "я": if !mine { return false }
            case "входящие": if mine { return false }
            case "удалено", "удалённые", "удаленные": if removed == nil { return false }
            case "правки", "изменённые", "измененные": if !changed { return false }
            case "ссылки", "ссылку", "ссылка": if targets.isEmpty && !PhantomRadar.hasURL(text) { return false }
            case "фото", "голосовые", "видео", "файлы": if kind != word { return false }
            case "вчера", "сегодня", "неделя", "за-неделю":
                let back = word == "вчера" ? 1 : (word == "сегодня" ? 0 : 6)
                guard let lower = calendar.date(byAdding: .day, value: -back, to: start),
                      let upper = calendar.date(byAdding: .day, value: back == 1 ? 0 : 1, to: start),
                      events.contains(where: { Double($0) >= lower.timeIntervalSince1970 && Double($0) < upper.timeIntervalSince1970 }) else { return false }
            default:
                if word.hasPrefix("от:"), let uid = Int64(word.dropFirst(3)) {
                    if sender != uid { return false }
                } else if !corpus.localizedCaseInsensitiveContains(String(word)) { return false }
            }
        }
        return true
    }
}

enum PhantomRadar {
    static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    static func urls(_ text: String) -> [String] {
        let sample = String(text.prefix(16384))
        return detector?.matches(in: sample, range: NSRange(location: 0, length: sample.utf16.count)).compactMap { $0.url?.absoluteString } ?? []
    }
    static func hasURL(_ text: String) -> Bool { !urls(text).isEmpty }
    static func mixed(_ s: String) -> Bool {
        s.range(of: "[A-Za-z]", options: .regularExpression) != nil && s.range(of: "[А-Яа-яЁё]", options: .regularExpression) != nil
    }
    static func report(_ text: String, hidden: [String], file: String) -> [String] {
        var lines: [String] = []
        let sample = String(text.prefix(16384))
        if sample.unicodeScalars.contains(where: { [0x200B,0x200C,0x200E,0x200F,0xFEFF,0x2060].contains($0.value) || (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value) }) {
            lines.append("Скрытые символы или смена направления письма")
        }
        if sample.split(whereSeparator: { $0.isWhitespace }).contains(where: { $0.hasPrefix("@") && mixed(String($0)) }) {
            lines.append("В имени смешаны кириллица и латиница")
        }
        if sample.range(of: #"(?i)(код|парол|login|otp|code).{0,30}[0-9]{4,8}"#, options: .regularExpression) != nil {
            lines.append("Возможный код входа. Никому его не сообщайте")
        }
        let name = file.lowercased()
        if name.range(of: #"\.(exe|com|bat|cmd|js|scr|vbs|ipa|apk|mobileconfig|dmg|sh|ps1)$"#, options: .regularExpression) != nil {
            lines.append("Установщик, профиль или исполняемый файл")
        }
        if name.range(of: #"\.(pdf|jpg|png|docx?|mp4|zip)\.[a-z0-9]+$"#, options: .regularExpression) != nil {
            lines.append("Двойное расширение файла")
        }
        var seen = Set<String>()
        for raw in (hidden + urls(sample)).prefix(30) where seen.insert(raw).inserted {
            guard let url = URL(string: raw), let host = url.host?.lowercased() else {
                lines.append("Проверьте адрес вручную"); continue
            }
            var flags = [String]()
            if hidden.contains(raw) { flags.append("ссылка под текстом") }
            if url.scheme?.lowercased() == "http" { flags.append("HTTP без шифрования") }
            if url.user != nil { flags.append("логин в адресе") }
            if host.contains("xn--") || mixed(host) || mixed(String(raw.split(separator: "/").dropFirst().first ?? "")) { flags.append("проверьте алфавит") }
            if host.range(of: #"^[0-9.]+$"#, options: .regularExpression) != nil || host.contains(":") { flags.append("IP вместо домена") }
            if ["bit.ly","t.co","tinyurl.com","goo.gl","clck.ru"].contains(host) { flags.append("сокращённая ссылка") }
            lines.append(([host] + flags).joined(separator: " · "))
        }
        return lines.isEmpty ? ["Явных признаков не найдено. Это не гарантия безопасности."] : lines
    }
}

struct PhantomRecord: Codable {
    let id: UUID
    let date: Date
    let message: Int32?
    let type: String
    let text: String
    let file: Data?
    var trashed: Date?
    init(_ type: String, _ text: String, message: Int32? = nil, file: Data? = nil) {
        self.id = UUID()
        self.date = Date()
        self.message = message
        self.type = type
        self.text = text
        self.file = file
    }
}

enum PhantomCipher {
    static func seal(_ rows: [PhantomRecord], key: SymmetricKey, scope: String) throws -> Data {
        let box = try AES.GCM.seal(JSONEncoder().encode(rows), using: key, authenticating: Data(scope.utf8))
        guard let data = box.combined else { throw CocoaError(.fileWriteUnknown) }
        return data
    }
    static func open(_ data: Data, key: SymmetricKey, scope: String) throws -> [PhantomRecord] {
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key, authenticating: Data(scope.utf8))
        return try JSONDecoder().decode([PhantomRecord].self, from: plain)
    }
    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    static func prune(_ rows: [PhantomRecord], days: Int, now: Date = Date()) -> [PhantomRecord] {
        rows.filter { item in
            if let date = item.trashed { return now.timeIntervalSince(date) < 7 * 86400 }
            return item.type != "Черновик" || now.timeIntervalSince(item.date) < Double(days) * 86400
        }
    }
}
enum PhantomMask {
    static func scrub(_ text: String) -> String {
        var result = text
        for pattern in [#"(?i)(?:https?://|www\.|t\.me/)\S+"#, #"[\w.+-]+@[\w.-]+"#, #"@[\p{L}0-9_]+"#, #"\+?\d[\d ()-]{2,}\d"#] {
            result = result.replacingOccurrences(of: pattern, with: "•••", options: .regularExpression)
        }
        return result
    }
}
