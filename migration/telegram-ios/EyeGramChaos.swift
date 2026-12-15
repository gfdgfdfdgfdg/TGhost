import UIKit
import Network
import SwiftUI

private struct ChaosDesign: Codable {
    static let stages = ["shake","fracture","blur","visions","rgb","chromatic","particles","zoom"]
    static let titles = ["Тряска камеры","Разлом текста","Шлейф движения","Галлюцинации","RGB Split","Хроматическая аберрация","Частицы","Приближение"]
    var preset = "rift"
    var lines = ["CHAOS ENGINE"]
    var font = "mono"
    var size = 18
    var colors = ["#92E7FF","#C594FF","#FF5682"]
    var speed = 100
    var duration = 14
    var sequence = stages
    var shake = 48
    var fracture = 85
    var blur = 60
    var visions = 44
    var rgb = 75
    var chromatic = 52
    var particles = 60
    var zoom = 75

    static func template(_ name:String) -> ChaosDesign {
        var c = ChaosDesign()
        c.preset = name
        if name == "echo" {
            c.colors = ["#D8FFEF","#63C8DD","#A396FF"]
            c.font = "serif"
            c.sequence = ["visions","blur","particles","zoom"]
            c.visions = 85
            c.duration = 20
            c.speed = 75
        } else if name == "spectrum" {
            c.font = "bold"
            c.colors = ["#FFD893","#F398F1","#66DDEB"]
            c.sequence = ["rgb","chromatic","fracture","particles","shake"]
            c.chromatic = 90
            c.rgb = 95
        }
        return c
    }

    var palette: [UIColor] {
        colors.map { hex in
            let v = UInt32(hex.dropFirst(),radix:16) ?? 0xffffff
            return UIColor(red:CGFloat((v >> 16) & 255)/255, green:CGFloat((v >> 8) & 255)/255,
                           blue:CGFloat(v & 255)/255, alpha:1)
        }
    }

    static func decode(_ raw:Any?) -> ChaosDesign? {
        guard let dict = raw as? [String:Any], let bytes = try? JSONSerialization.data(withJSONObject:dict),
              let c = try? JSONDecoder().decode(Self.self,from:bytes),
              (1...3).contains(c.lines.count), c.lines.allSatisfy({ !$0.isEmpty && $0.utf16.count <= 48 }),
              (6...40).contains(c.duration), (50...150).contains(c.speed), (12...24).contains(c.size),
              c.colors.count == 3, (1...8).contains(c.sequence.count),
              c.sequence.allSatisfy({ stages.contains($0) }),
              [c.shake,c.fracture,c.blur,c.visions,c.rgb,c.chromatic,c.particles,c.zoom].allSatisfy({ (0...100).contains($0) })
        else { return nil }
        return c
    }
}

private enum ChaosPreferences {
    static let changed = Notification.Name("EyeGram.ChaosChanged")
    static func mode(_ account:String) -> Int {
        let chosen = UserDefaults.standard.integer(forKey:"EyeGram.Chaos.View."+account)
        if UIAccessibility.isReduceMotionEnabled { return max(2,chosen) }
        return chosen
    }
}

extension EyeGramAccess {
    fileprivate func chaos(_ account:String, peer:String, editor:Bool, data:[String:Any],
                           done:@escaping ([String:Any]?)->Void) {
        var body = data
        body["key"] = Self.badgeKey(peer)
        installationCall(account,path:editor ? "api/v2/chaos/editor" : "api/v2/chaos/read",body:body,done:done)
    }
}

// Render only the decoration. The Telegram avatar, status controls and hit areas stay native.
public final class EyeGramChaosView: UIView {
    private var account = ""
    private var peer = ""
    private var shown = false
    private var stopped = false
    private var epoch = 0
    private var revision = 0
    private var design: ChaosDesign?
    private var ink: [UIColor] = []
    private var reachability: NWPathMonitor?
    private var offline = false
    private var check: Timer?
    private var frames: Timer?
    private var start: CFTimeInterval = 0
    private var mode = 0
    private let stop = UIButton(type:.system)

    public override init(frame:CGRect) {
        super.init(frame:frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        stop.setImage(UIImage(systemName:"pause.circle.fill"),for:.normal)
        stop.accessibilityLabel = "Остановить живой профиль"
        stop.tintColor = .white
        stop.addTarget(self,action:#selector(pauseHere),for:.touchUpInside)
        addSubview(stop)
        isHidden = true
        for note in [UIApplication.didBecomeActiveNotification, UIApplication.willResignActiveNotification,
                     UIAccessibility.reduceMotionStatusDidChangeNotification, ChaosPreferences.changed,
                     Notification.Name("EyeGram.BadgeChanged")] {
            NotificationCenter.default.addObserver(self,selector:#selector(reset(_:)),name:note,object:nil)
        }
    }
    required init?(coder:NSCoder) { fatalError() }
    deinit { reachability?.cancel(); check?.invalidate(); frames?.invalidate() }

    public override func hitTest(_ point:CGPoint, with event:UIEvent?) -> UIView? {
        guard !isHidden,stop.frame.contains(point) else { return nil }
        return stop
    }
    public override func didMoveToWindow() {
        super.didMoveToWindow()
        restart()
    }
    @objc private func pauseHere() {
        stopped = true
        shutdown()
    }
    @objc private func reset(_ note:Notification) {
        if note.name == UIApplication.willResignActiveNotification { shutdown() }
        else { restart() }
    }
    public func bind(account:String,peer:String) {
        guard self.account != account || self.peer != peer else { return }
        self.account = account
        self.peer = peer
        stopped = false
        restart()
    }
    public func position(in host:UIView, center:CGPoint, diameter:CGFloat, visible:Bool) {
        frame = CGRect(x:0,y:center.y-diameter*0.5-10,width:host.bounds.width,height:diameter+20)
        avatar = CGPoint(x:center.x,y:bounds.midY)
        radius = diameter/2
        stop.frame = CGRect(x:avatar.x+radius*0.68-18,y:avatar.y-radius*0.76-18,width:36,height:36)
        let next = visible && diameter>60 && host.bounds.width>160
        let changed = next != shown
        shown = next
        if superview !== host { host.addSubview(self) }
        if changed { restart() }
    }
    private var avatar = CGPoint.zero
    private var radius:CGFloat = 0
    private func clearArt() {
        frames?.invalidate()
        frames = nil
        isHidden = true
        revision = 0
        design = nil
        ink = []
    }
    private func shutdown() {
        epoch += 1
        reachability?.cancel()
        reachability = nil
        offline = false
        check?.invalidate()
        check = nil
        clearArt()
    }
    private func restart() {
        shutdown()
        mode = ChaosPreferences.mode(account)
        guard shown, window != nil, !peer.isEmpty, !stopped, mode<3,
              UIApplication.shared.applicationState == .active else { return }
        let monitor = NWPathMonitor()
        reachability = monitor
        monitor.pathUpdateHandler = { [weak self,weak monitor] path in
            guard let self = self,let monitor = monitor,self.reachability === monitor else { return }
            if path.status != .satisfied {
                self.offline = true
                self.epoch += 1
                self.check?.invalidate()
                self.clearArt()
            } else if self.offline {
                self.offline = false
                self.poll(self.epoch)
            }
        }
        monitor.start(queue:.main)
        poll(epoch)
    }
    private func poll(_ ticket:Int) {
        guard ticket == epoch, window != nil, EyeGramAccess.shared.isCurrent(account) else { shutdown(); return }
        let sent = CACurrentMediaTime()
        EyeGramAccess.shared.chaos(account,peer:peer,editor:false,data:["version":revision]) { [weak self] value in
            guard let self = self, self.epoch == ticket else { return }
            if value?["active"] as? Bool == true, let v = value?["version"] as? Int, v>0 {
                if self.revision != v {
                    self.clearArt()
                    if let c = ChaosDesign.decode(value?["config"]) {
                        self.revision = v
                        let elapsed = (value?["elapsedMs"] as? NSNumber)?.doubleValue ?? 0
                        let transit = min(1,(CACurrentMediaTime()-sent)*0.5)
                        self.play(c,elapsed:elapsed/1000+transit)
                    }
                }
            } else { self.clearArt() }
            let delay:TimeInterval = value?["active"] == nil ? 6 : 4
            self.check = Timer.scheduledTimer(withTimeInterval:delay,repeats:false) { [weak self] _ in
                guard let self = self, self.epoch == ticket else { return }
                self.poll(ticket)
            }
        }
    }
    private func play(_ c:ChaosDesign,elapsed:TimeInterval) {
        design = c
        ink = c.palette
        start = CACurrentMediaTime()-elapsed
        isHidden = false
        stop.accessibilityLabel = mode == 2 ? "Скрыть живой профиль" : "Остановить живой профиль"
        setNeedsDisplay()
        guard mode < 2 else { return }
        let slow = ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= 2
        let fps:Double = slow ? 12 : (mode == 0 ? 30 : 20)
        let timer = Timer(timeInterval:1/fps,repeats:true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            self.setNeedsDisplay()
        }
        frames = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    public override func draw(_ rect:CGRect) {
        guard let c = design, let ctx = UIGraphicsGetCurrentContext(), radius>0 else { return }
        let power:CGFloat = mode == 0 ? 1 : (mode == 1 ? 0.42 : 0)
        let t = mode == 2 ? CGFloat.zero : CGFloat(max(0,CACurrentMediaTime()-start))*CGFloat(c.speed)/100
        let progress = (t / CGFloat(c.duration)).truncatingRemainder(dividingBy:1)
        let step = progress * CGFloat(c.sequence.count)
        let stage = c.sequence[min(Int(step),c.sequence.count-1)]
        let envelope = sin(.pi * (step-floor(step)))
        func amount(_ name:String,_ value:Int) -> CGFloat {
            guard c.sequence.contains(name) else { return 0 }
            return power * CGFloat(value)/100 * (stage == name ? 0.18+0.82*envelope*envelope : 0.18)
        }
        let shake = amount("shake",c.shake)
        let zoom = amount("zoom",c.zoom)
        let rgb = amount("rgb",c.rgb)
        let fringe = amount("chromatic",c.chromatic)
        let trail = amount("blur",c.blur)
        let echo = amount("visions",c.visions)
        let split = amount("fracture",c.fracture)
        let dust = amount("particles",c.particles)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x:avatar.x+shake*2*sin(12*t),y:avatar.y+shake*1.5*cos(9*t))
        let scale = 1+0.07*zoom
        ctx.scaleBy(x:scale,y:scale)
        for i in 0..<3 {
            let a = CGFloat(i)*2.094 + t*0.36
            let ring = UIBezierPath(arcCenter: .zero,radius:radius+3+fringe*CGFloat(i),startAngle:a,endAngle:a+1.67,clockwise:true)
            ring.lineWidth = 1.6
            ink[i].withAlphaComponent(0.71).setStroke()
            ring.stroke()
        }
        if dust>0 {
            let count = mode == 0 && !ProcessInfo.processInfo.isLowPowerModeEnabled ? 32 : 14
            for i in 0..<count {
                let k = CGFloat(i)
                let x = (radius+9+k.truncatingRemainder(dividingBy:8)*8)*(i%2 == 0 ? 1 : -1)
                let y = sin(k*2.35+t*0.65)*radius
                ink[i%3].withAlphaComponent(dust*(0.6+0.3*sin(k+t))).setFill()
                ctx.fillEllipse(in:CGRect(x:x+5*cos(t+k),y:y,width:2.5,height:2.5))
            }
        }
        let lineIndex = min(Int(progress*CGFloat(c.lines.count)),c.lines.count-1)
        let text = c.lines[lineIndex] as NSString
        let pt = CGFloat(c.size)
        let font:UIFont
        switch c.font {
        case "mono": font = UIFont.monospacedSystemFont(ofSize:pt,weight:.bold)
        case "serif": font = UIFont(name:"Georgia-Bold",size:pt) ?? .boldSystemFont(ofSize:pt)
        case "rounded":
            let f = UIFont.boldSystemFont(ofSize:pt)
            font = UIFont(descriptor:f.fontDescriptor.withDesign(.rounded) ?? f.fontDescriptor,size:pt)
        default: font = .systemFont(ofSize:pt,weight:.black)
        }
        let w = min(bounds.width-36,max(118,radius*2.9))
        let h = min(radius*1.1,pt*2.6)
        let box = CGRect(x:-w/2,y:radius-h+5,width:w,height:h)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byCharWrapping
        var f = font
        var attributes:[NSAttributedString.Key:Any] = [.font:f,.paragraphStyle:paragraph]
        func measured() -> CGFloat {
            text.boundingRect(with:CGSize(width:w-12,height:1000),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes,context:nil).height
        }
        while measured()>h-2 && f.pointSize>9 {
            f = f.withSize(f.pointSize-1)
            attributes[.font] = f
        }
        let height = min(h,ceil(measured())+2)
        let area = CGRect(x:box.minX+6,y:box.midY-height/2,width:w-12,height:height)
        UIColor.black.withAlphaComponent(0.68).setFill()
        UIBezierPath(roundedRect:area.insetBy(dx:-6,dy:-2),cornerRadius:8).fill()
        func paint(_ dx:CGFloat,_ dy:CGFloat,_ color:UIColor,_ opacity:CGFloat) {
            guard opacity>0.01 else { return }
            attributes[.foregroundColor] = color.withAlphaComponent(opacity)
            text.draw(with:area.offsetBy(dx:dx,dy:dy),options:[.usesLineFragmentOrigin,.usesFontLeading],attributes:attributes,context:nil)
        }
        paint(9*sin(t*2),-12*echo,ink[1],echo*0.36)
        paint(-11*cos(t*1.4),-19*echo,ink[2],echo*0.24)
        if trail>0 {
            for j in 1...4 {
                ctx.setShadow(offset:.zero,blur:trail*3,color:ink[0].cgColor)
                paint(-CGFloat(j)*trail*2.2,0,ink[0],0.17*trail)
            }
            ctx.setShadow(offset:.zero,blur:0,color:nil)
        }
        paint(-3*rgb,-1.7*fringe,ink[1],0.56*rgb+0.27*fringe)
        paint(3*rgb,1.7*fringe,ink[2],0.56*rgb+0.27*fringe)
        if split>0 {
            for j in 0..<5 {
                ctx.saveGState()
                ctx.clip(to:CGRect(x:-w,y:area.minY+CGFloat(j)*height/5,width:2*w,height:height/5+0.3))
                paint(split*4*sin(CGFloat(j)*2.6+t*7),0,ink[0],1)
                ctx.restoreGState()
            }
        } else { paint(0,0,ink[0],1) }
    }
}

private struct ChaosSettings: SwiftUI.View {
    let account:String
    @State private var mode = 0
    @State private var data:[String:Any]?
    @State private var status = ""
    private let names = ["Полные эффекты","Умеренные эффекты","Минимальные эффекты","Отключить"]
    var body: some SwiftUI.View {
        Section(header: Text("Живые профили EyeGram")) {
            Picker("Эффекты",selection:Binding(get:{ self.mode },set:{ value in
                self.mode = value
                UserDefaults.standard.set(value,forKey:"EyeGram.Chaos.View."+self.account)
                NotificationCenter.default.post(name:ChaosPreferences.changed,object:nil)
            })) {
                ForEach(0..<4,id:\.self) { i in Text(self.names[i]).tag(i) }
            }
            Text("При уменьшении движения iOS анимация отключается. Кнопка паузы на аватаре скрывает оформление до закрытия профиля.").font(.footnote)
            if let payload = data {
                NavigationLink(destination:ChaosEditor(account:account,initial:payload)) { Text("CHAOS ENGINE") }
            } else if !status.isEmpty {
                Button(status) { load() }
            }
        }.onAppear {
            self.mode = UserDefaults.standard.integer(forKey:"EyeGram.Chaos.View."+self.account)
            self.load()
        }
    }
    private func load() {
        EyeGramAccess.shared.chaos(account,peer:account,editor:true,data:[:]) { reply in
            if reply?["version"] as? Int != nil {
                self.data = reply
                self.status = ""
            } else {
                self.data = nil
                switch reply?["error"] as? String {
                case "admin_only","forbidden": self.status = ""
                case "approval_required","account_mismatch": self.status = "CHAOS ENGINE · подтвердите Telegram ID у владельца EyeGram и нажмите сюда"
                default: self.status = "Обновить доступ к живому профилю"
                }
            }
        }
    }
}

private struct ChaosEditor: SwiftUI.View {
    let account:String
    let initial:[String:Any]
    @State private var draft = ChaosDesign()
    @State private var active = false
    @State private var version = -1
    @State private var busy = false
    @State private var message = ""
    @State private var allowed = true
    private let paths:[WritableKeyPath<ChaosDesign,Int>] = [
        \.shake,\.fracture,\.blur,\.visions,\.rgb,\.chromatic,\.particles,\.zoom
    ]
    private func slider(_ label:String,_ field:WritableKeyPath<ChaosDesign,Int>,_ lo:Double=0,_ hi:Double=100) -> some SwiftUI.View {
        VStack(alignment:.leading) {
            Text(label+"  ·  "+String(draft[keyPath:field])).font(.footnote)
            Slider(value:Binding<Double>(get:{Double(self.draft[keyPath:field])},
                set:{self.draft[keyPath:field]=Int($0)}),in:lo...hi,step:1)
        }
    }
    private func install(_ reply:[String:Any]) {
        version = reply["version"] as? Int ?? -1
        active = version == 0 || (reply["active"] as? Bool ?? false)
        draft = ChaosDesign.decode(reply["config"]) ?? ChaosDesign()
        while draft.lines.count<3 { draft.lines.append("") }
    }
    private func reload() {
        busy = true
        EyeGramAccess.shared.chaos(account,peer:account,editor:true,data:[:]) { reply in
            self.busy = false
            guard let reply = reply, reply["version"] != nil else {
                self.message = "Не удалось получить настройки."
                return
            }
            self.install(reply)
            self.message = "Загружена серверная версия."
        }
    }
    private func publish() {
        var c = draft
        c.lines = c.lines.map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !c.lines.isEmpty, c.lines.allSatisfy({ $0.utf16.count<=48 }),
              c.colors.allSatisfy({ $0.range(of:"^#[0-9a-fA-F]{6}$",options:.regularExpression) != nil }),
              let bytes = try? JSONEncoder().encode(c),
              let config = try? JSONSerialization.jsonObject(with:bytes) as? [String:Any] else {
            message = "Проверьте длину надписей и цвета #RRGGBB."
            return
        }
        busy = true
        let payload:[String:Any] = ["version":version,"active":active,"config":config]
        EyeGramAccess.shared.chaos(account,peer:account,editor:true,data:payload) { reply in
            self.busy = false
            guard let v = reply?["version"] as? Int else {
                switch reply?["error"] as? String {
                case "version_conflict": self.message = "Есть более новая версия. Загрузите её перед изменениями."
                case "admin_only","approval_required","account_mismatch","forbidden":
                    self.allowed = false
                    self.message = "Доступ к публикации отозван."
                case "invalid_config": self.message = "Проверьте надписи. Разметка и управляющие символы запрещены."
                default: self.message = "Нет подтверждения. Обновите с сервера."
                }
                return
            }
            self.version = v
            self.message = self.active ? "Оформление опубликовано." : "Оформление отключено."
            NotificationCenter.default.post(name:ChaosPreferences.changed,object:nil)
        }
    }
    private var composition: some SwiftUI.View {
        Section(header:Text("Композиция")) {
            Picker("Пресет",selection:Binding(get:{self.draft.preset},set:{ value in
                let lines = self.draft.lines
                self.draft = ChaosDesign.template(value)
                self.draft.lines = lines
            })) {
                Text("Разлом").tag("rift")
                Text("Эхо").tag("echo")
                Text("Спектр").tag("spectrum")
            }
            Picker("Шрифт",selection:$draft.font) {
                Text("Жирный").tag("bold")
                Text("Моно").tag("mono")
                Text("С засечками").tag("serif")
                Text("Круглый").tag("rounded")
            }
            slider("Кегль",\.size,12,24)
            slider("Скорость, %",\.speed,50,150)
            slider("Цикл при 100%, с",\.duration,6,40)
        }
    }
    private var lettering: some SwiftUI.View {
        Section(header:Text("До трёх надписей по 48 символов")) {
            ForEach(0..<3,id:\.self) { i in
                TextField("Надпись "+String(i+1),text:Binding(get:{
                    self.draft.lines.indices.contains(i) ? self.draft.lines[i] : ""
                },set:{ value in
                    if self.draft.lines.indices.contains(i) { self.draft.lines[i] = value }
                }))
            }
            ForEach(0..<3,id:\.self) { i in
                HStack {
                    Circle().fill(Color(self.draft.palette[i])).frame(width:22,height:22)
                    TextField("#RRGGBB",text:Binding(get:{self.draft.colors[i]},set:{self.draft.colors[i]=$0}))
                        .autocapitalization(.allCharacters).disableAutocorrection(true)
                }
            }
        }
    }
    private var timeline: some SwiftUI.View {
        Section(header:Text("Сценарий · стрелка поднимает эффект на шаг")) {
            ForEach(draft.sequence,id:\.self) { key in
                HStack {
                    Text(ChaosDesign.titles[ChaosDesign.stages.firstIndex(of:key) ?? 0])
                    Spacer()
                    Button("↑") {
                        if let i = self.draft.sequence.firstIndex(of:key), i>0 {
                            self.draft.sequence.swapAt(i,i-1)
                        }
                    }.buttonStyle(BorderlessButtonStyle())
                    Button("Убрать") {
                        if self.draft.sequence.count>1 { self.draft.sequence.removeAll { $0==key } }
                    }.buttonStyle(BorderlessButtonStyle())
                }
            }
            ForEach(0..<8,id:\.self) { i in
                if !self.draft.sequence.contains(ChaosDesign.stages[i]) {
                    Button("+ "+ChaosDesign.titles[i]) { self.draft.sequence.append(ChaosDesign.stages[i]) }
                }
            }
        }
    }
    var body: some SwiftUI.View {
        Form {
            Section(header:Text("Публично в EyeGram")) {
                Toggle("Включено",isOn:$active)
                Button("Применить") { publish() }.disabled(!allowed || version<0)
                if !message.isEmpty { Text(message).font(.footnote) }
                Button("Загрузить с сервера") { reload() }
            }
            composition
            lettering
            Section(header:Text("Интенсивность")) {
                ForEach(0..<8,id:\.self) { i in
                    self.slider(ChaosDesign.titles[i],self.paths[i])
                }
            }
            timeline
        }.disabled(busy).navigationBarTitle("CHAOS ENGINE",displayMode:.inline)
        .onAppear { if self.version<0 { self.install(self.initial) } }
    }
}
