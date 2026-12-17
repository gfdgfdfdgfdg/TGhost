import Foundation
import CryptoKit
let now = Date()
let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now)!
let t = Int(yesterday.timeIntervalSince1970)
let a = PhantomEntry(id: 5, sender: 91, mine: false, sent: t, removed: t+9, versions: [
    .init(at: t, body: "Первая подпись", media: "фото"),
    .init(at: t+5, body: "Вторая", media: "фото")
], kind: "фото", details: [], targets: ["http://bit.ly/123"])
precondition(a.snapshot(t-1) == nil && a.snapshot(t)?.body == "Первая подпись")
precondition(a.snapshot(t+5)?.body == "Вторая" && a.snapshot(t+9) == nil)
precondition(a.matches("удалённые фото вчера от:91 подпись ссылки правки", now: now))
precondition(!a.matches("мои") && !a.matches("от:11") && !a.matches("голосовые"))
let report = PhantomRadar.report("@Exаmple\u{202E} код 123456", hidden: a.targets, file: "photo.jpg.exe").joined()
for indicator in ["Скрытые", "латиница", "код входа", "Двойное", "HTTP", "сокращённая"] { precondition(report.contains(indicator)) }
let key = SymmetricKey(size: .bits256)
let note = PhantomRecord("Заметка", "личное", message: 5)
let draft = PhantomRecord("Черновик", "фраза")
let bytes = try PhantomCipher.seal([note], key: key, scope: "a1.t3")
let opened = try PhantomCipher.open(bytes, key: key, scope: "a1.t3")
precondition(opened.first?.id == note.id)
precondition((try? PhantomCipher.open(bytes, key: key, scope: "a2.t3")) == nil)
var tampered = bytes
tampered[0] ^= 1
precondition((try? PhantomCipher.open(tampered, key: key, scope: "a1.t3")) == nil)
precondition(PhantomCipher.prune([draft,note], days: 1, now: now.addingTimeInterval(90000)).count == 1)
var trash = note
trash.trashed = now
precondition(PhantomCipher.prune([trash], days: 30, now: now.addingTimeInterval(8*86400)).isEmpty)
precondition(PhantomMask.scrub("@name xxx@ex.org +123456789 https://example.com") == "••• ••• ••• •••")
print("History, filters, risk indicators, isolation, tampering, retention and masks passed")
