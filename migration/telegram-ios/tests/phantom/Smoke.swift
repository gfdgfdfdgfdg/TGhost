import UIKit
import AVFoundation

@main
final class Smoke: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    let chat = UIViewController()
    let a = PhantomSession(scope: "A.17.1")
    let b = PhantomSession(scope: "A.17.2")
    var sent = 0
    var started = false
    var complete = Set<String>()
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey:Any]?) -> Bool {
        let w = UIWindow(frame: UIScreen.main.bounds)
        w.rootViewController = chat
        window = w
        w.makeKeyAndVisible()
        return true
    }
    func applicationDidBecomeActive(_ application: UIApplication) {
        guard !started else { return }
        started = true
        DispatchQueue.main.asyncAfter(deadline: .now()+0.5) { self.run() }
    }
    func done(_ part: String) {
        complete.insert(part)
        if complete.count == 4 {
            let out = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("passed")
            try! complete.sorted().joined(separator: ", ").write(to: out, atomically: true, encoding: .utf8)
        }
    }
    func run() {
        let view = chat.view!
        a.attach(view, host: view)
        a.store.set("delay",3)
        a.store.set("switcher",true)
        let input = NSAttributedString(string: "Синтетическое сообщение")
        let deliver = { self.sent += 1 }
        precondition(a.delay(input, valid: { true }, proceed: deliver))
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        precondition(!a.visible)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        precondition(a.visible)
        precondition(a.delay(input, valid: { true }, proceed: deliver))
        a.detach()
        b.attach(view, host: view)
        b.store.set("delay",3)
        precondition(b.delay(input, valid: { true }, proceed: deliver))
        b.stop()
        precondition(b.delay(input, valid: { true }, proceed: deliver))
        DispatchQueue.main.asyncAfter(deadline:.now()+4.5) {
            precondition(self.sent == 1)
            self.done("background, chat switch and undo")
        }
        let item = PhantomEntry(id: 1, sender: 2, mine: false, sent: 1, removed: nil, versions: [.init(at:1,body:"Пример",media:"текст"),.init(at:4,body:"Исправлено",media:"текст")],kind:"текст",details:[],targets:[])
        let sheet = PhantomSheet("Тест", b)
        sheet.find([item], journal: true)
        precondition(sheet.tableView.numberOfRows(inSection: 0) >= 3)
        sheet.rewind([item])
        sheet.preferences()
        precondition(sheet.tableView.numberOfRows(inSection: 0) >= 10)
        sheet.replay([item])
        done("UIKit sheets")
        let line = PhantomReplay.lines([item])
        func video(_ sound: Bool) {
            PhantomReplay.export(line, sound: sound) { url in
                guard let url else { fatalError("No MP4") }
                let output = AVURLAsset(url: url)
                let size = output.tracks(withMediaType: .video).first?.naturalSize
                precondition(size == CGSize(width:720,height:1280))
                precondition(output.tracks(withMediaType:.audio).isEmpty == !sound)
                precondition(CMTimeGetSeconds(output.duration) > 1)
                try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
                self.done(sound ? "MP4 with soundtrack" : "silent MP4")
                if !sound { video(true) }
            }
        }
        video(false)
    }
}
