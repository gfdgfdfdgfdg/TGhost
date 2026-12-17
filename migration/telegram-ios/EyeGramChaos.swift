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
        if name == "wings" {
            c.colors = ["#D8EFFF","#566687","#CFF4FF"]
            c.sequence = ["particles","zoom","chromatic"]
        } else if name == "inferno" || name == "ice" {
            c.colors = name == "ice" ? ["#DCF8FF","#55C8FF","#A390FF"] : ["#FFE2AC","#E44420","#FD7228"]
            c.sequence = ["particles","visions","blur"]
        } else if name == "echo" {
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
    private let visits = VisitPanel()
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
    private weak var horizon: EventHorizon?
    private var completedRevision = 0
    private var launch: DispatchWorkItem?
    private var attempts = 0
    private var capturedRegion = CGRect.zero
    private let parallax = UIInterpolatingMotionEffect(keyPath:"center.x",type:.tiltAlongHorizontalAxis)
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
        if window == nil { completedRevision = 0; stopped = false }
        visits.update(self,account,peer)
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
        visits.update(self,account,peer)
        completedRevision = 0
        stopped = false
        restart()
    }
    public func position(in host:UIView, center:CGPoint, diameter:CGFloat, visible:Bool) {
        frame = CGRect(x:0,y:center.y-diameter*0.5-10,width:host.bounds.width,height:diameter+20)
        avatar = CGPoint(x:center.x,y:bounds.midY)
        radius = diameter/2
        stop.frame = CGRect(x:avatar.x+radius*0.68-18,y:avatar.y-radius*0.76-18,width:36,height:36)
        let current = captureRegion(host)
        if let effect = horizon, abs(current.midY-capturedRegion.midY)>12 || abs(current.height-capturedRegion.height)>10 || current.width != capturedRegion.width {
            effect.finish()
            horizon = nil
        }
        let next = visible && diameter>60 && host.bounds.width>160
        let changed = next != shown
        shown = next
        if superview !== host { host.addSubview(self) }
        if changed { restart() }
        else if next { scheduleCapture() }
    }
    private var avatar = CGPoint.zero
    private var radius:CGFloat = 0
    private func clearArt() {
        removeMotionEffect(parallax)
        launch?.cancel()
        launch = nil
        attempts = 0
        horizon?.finish()
        horizon = nil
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
        guard ticket == epoch, window != nil, shown, !offline, !stopped else { return }
        guard EyeGramAccess.shared.isCurrent(account) else {
            clearArt()
            check?.invalidate()
            check = Timer.scheduledTimer(withTimeInterval:2,repeats:false) { [weak self] _ in self?.poll(ticket) }
            return
        }
        let sent = CACurrentMediaTime()
        EyeGramAccess.shared.chaos(account,peer:peer,editor:false,data:["version":revision]) { [weak self] value in
            guard let self = self, self.epoch == ticket else { return }
            guard EyeGramAccess.shared.isCurrent(self.account) else { self.poll(ticket); return }
            if value?["active"] as? Bool == false { self.completedRevision = 0 }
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
        if c.preset == "wings" && mode == 0 {
            parallax.minimumRelativeValue = -4
            parallax.maximumRelativeValue = 4
            addMotionEffect(parallax)
        }
        scheduleCapture()
        let slow = ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= 2
        let fps:Double = slow ? 12 : (mode == 0 ? 30 : 20)
        let timer = Timer(timeInterval:1/fps,repeats:true) { [weak self] timer in
            guard let self = self else { timer.invalidate(); return }
            self.setNeedsDisplay()
        }
        frames = timer
        RunLoop.main.add(timer,forMode:.common)
    }

    private func captureRegion(_ host:UIView) -> CGRect {
        frame.insetBy(dx:0,dy:-min(56,radius)).intersection(host.bounds)
    }

    // Only completed playback consumes a publication. Layout and account changes
    // must not suppress a new viewer or a new revision of the same preset.
    private func scheduleCapture() {
        guard mode < 2, design?.preset == "singularity", revision != completedRevision,
              horizon == nil, launch == nil, attempts < 3, window != nil, shown else { return }
        let ticket = epoch
        let version = revision
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, ticket == self.epoch, version == self.revision else { return }
            self.launch = nil
            guard let host = self.superview, let c = self.design, self.window != nil,
                  self.shown, !self.stopped, !self.offline, self.mode < 2,
                  EyeGramAccess.shared.isCurrent(self.account), !UIAccessibility.isReduceMotionEnabled else { return }
            let region = self.captureRegion(host)
            guard region.width > 120, region.height > 80 else { return }
            self.attempts += 1
            self.isHidden = true
            defer { self.isHidden = false }
            guard let effect = EventHorizon(host:host,region:region,moderate:self.mode == 1,rate:c.speed) else { return }
            self.capturedRegion = region
            self.horizon = effect
            effect.didComplete = { [weak self] in
                guard let self = self, ticket == self.epoch, version == self.revision else { return }
                self.completedRevision = version
                self.setNeedsDisplay()
            }
            host.insertSubview(effect,belowSubview:self)
        }
        launch = work
        DispatchQueue.main.asyncAfter(deadline:.now()+0.24,execute:work)
    }

    private func wings(_ ctx:CGContext,_ t:CGFloat,_ strength:CGFloat) {
        let span = max(0,min(132,bounds.midX-radius-8))
        guard span>28,let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
            colors:[UIColor.black.cgColor,ink[1].cgColor,UIColor.white.cgColor,ink[0].cgColor,UIColor.black.cgColor] as CFArray,
            locations:[0,0.28,0.4,0.61,1]) else { return }
        for side in [-1,1] {
            ctx.saveGState()
            ctx.scaleBy(x:CGFloat(side),y:1)
            ctx.translateBy(x:radius-3,y:0)
            for layer in 0..<3 {
                for j in (0..<9).reversed() {
                    let k = CGFloat(j)/8
                    let a = CGFloat(layer)
                    let beat = sin(2*t-0.7*k-0.22*a)*strength
                    let length = span*(1-0.23*a)*(1-k*0.41)
                    let tip = radius*(-0.84+1.57*k+beat*0.12)
                    let base = radius*(k-0.5)*0.46
                    let blade = UIBezierPath()
                    blade.move(to:CGPoint(x:0,y:base))
                    blade.addCurve(to:CGPoint(x:length,y:tip),
                        controlPoint1:CGPoint(x:length*0.45,y:base-radius*0.57),
                        controlPoint2:CGPoint(x:length*0.52,y:tip+radius*0.33))
                    blade.addQuadCurve(to:CGPoint(x:0,y:base+7),
                        controlPoint:CGPoint(x:length*0.42,y:tip+radius*0.56))
                    blade.close()
                    ctx.saveGState()
                    blade.addClip()
                    ctx.drawLinearGradient(gradient,start:CGPoint(x:0,y:base-16),
                        end:CGPoint(x:length,y:tip+14),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
                    ctx.restoreGState()
                    ink[2].withAlphaComponent(0.58).setStroke()
                    blade.lineWidth = 0.6
                    blade.stroke()
                }
            }
            ctx.restoreGState()
        }
    }

    private func mist(_ ctx:CGContext,_ time:CGFloat,_ cold:Bool) {
        let count = mode == 0 ? 20 : 10
        let color = cold ? ink[1] : ink[2]
        guard let gradient = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
            colors:[color.withAlphaComponent(0.27).cgColor,color.withAlphaComponent(0).cgColor] as CFArray,locations:nil) else { return }
        for i in 0..<count {
            let k = CGFloat(i)
            let phase = (time*0.19+k*0.618).truncatingRemainder(dividingBy:1)
            let x = (k.truncatingRemainder(dividingBy:2)==0 ? CGFloat(1) : -1)*(radius+12+sin(7*k+phase*5)*22)
            let pos = CGPoint(x:x,y:radius*(1-2*phase))
            ctx.saveGState()
            ctx.setAlpha(sin(phase*CGFloat.pi))
            ctx.drawRadialGradient(gradient,startCenter:pos,startRadius:0,endCenter:pos,endRadius:radius*(0.32+0.54*phase),options:[])
            ctx.restoreGState()
        }
    }
    public override func draw(_ rect:CGRect) {
        if horizon?.superview != nil { return }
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
        if c.preset == "singularity" {
            // A static accretion disk remains legible even without a Metal device.
            ctx.saveGState()
            ctx.rotate(by:-0.32)
            ctx.scaleBy(x:1,y:0.33)
            for i in 0..<4 {
                let r = radius * (1.18 + CGFloat(i)*0.12)
                let angle = t * (0.34+CGFloat(i)*0.07)+CGFloat(i)*1.5
                let band = UIBezierPath(arcCenter:.zero,radius:r,startAngle:angle,endAngle:angle+4.4,clockwise:true)
                band.lineWidth = i == 1 ? 5 : 2
                ink[i%3].withAlphaComponent(0.54).setStroke()
                band.stroke()
            }
            ctx.restoreGState()
        }
        if c.preset == "wings" { wings(ctx,t,power) }
        if c.preset == "inferno" || c.preset == "ice" { mist(ctx,t,c.preset == "ice") }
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
            if c.preset == "inferno" || c.preset == "ice" {
                ctx.setShadow(offset:CGSize(width:0,height:-1.5),blur:4+2*sin(t*3),color:ink[1].cgColor)
            }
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
        Section(header: Text("Живые профили"), footer: Text("При уменьшении движения iOS оформление статичное. Пауза на аватаре скрывает его до закрытия профиля.")) {
            Picker("Эффекты",selection:Binding(get:{ self.mode },set:{ value in
                self.mode = value
                UserDefaults.standard.set(value,forKey:"EyeGram.Chaos.View."+self.account)
                NotificationCenter.default.post(name:ChaosPreferences.changed,object:nil)
            })) {
                ForEach(0..<4,id:\.self) { i in Text(self.names[i]).tag(i) }
            }
            if let payload = data {
                NavigationLink(destination:ChaosEditor(account:account,initial:payload)) { HStack { Image(systemName:"waveform").foregroundColor(Color(EGOrbit.accent)); Text("CHAOS ENGINE") } }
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
                Text("Чёрная дыра").tag("singularity")
                Text("Стальные крылья").tag("wings")
                Text("Пламя и дым").tag("inferno")
                Text("Ледяной туман").tag("ice")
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

import MetalKit

private final class EventHorizon: MTKView, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let skyPass: MTLRenderPipelineState
    private let dustPass: MTLRenderPipelineState
    private let pixels: MTLTexture
    private var began: CFTimeInterval?
    private let reduced: Bool
    private var speed: Float = 1
    static let source = """
#include <metal_stdlib>
using namespace metal;
struct V {float4 p [[position]];float2 uv;float heat;float fade;};
float rnd(float2 p){float3 s=fract(p.xyx*float3(.1031,.103,.0973));s+=dot(s,s.yzx+33.33);return fract((s.x+s.y)*s.z);}
float noise2(float2 p){
 float2 a=floor(p),f=fract(p); f=f*f*(3.-2.*f);
 return mix(mix(rnd(a),rnd(a+float2(1,0)),f.x),mix(rnd(a+float2(0,1)),rnd(a+1.),f.x),f.y);
}
float2 rot(float2 p,float a){return float2(p.x*cos(a)-p.y*sin(a),p.x*sin(a)+p.y*cos(a));}
vertex V sky(uint i [[vertex_id]]){
 float2 u=float2((i<<1)&2,i&2);
 return {float4(u*float2(2,-2)+float2(-1,1),0,1),u,0,1};
}
fragment float4 lens(V f [[stage_in]],constant float4 &u [[buffer(0)]]){
 float t=u.x;
 float growing=smoothstep(.0,1.8,t)*(1.-smoothstep(2.28,2.85,t));
 float2 p=rot((f.uv-.5)*float2(u.y,1),.21);
 float r=length(p),R=.163*growing+.0001;
 float horizon=r/R;
 float3 col=float3(.009,.011,.024);
 if(horizon>1.){
   float2 b=p*(1.-R*R/max(.000001,r*r));
   float2 st=b*144.;
   col+=float3(.48,.65,1.)*step(.986,rnd(floor(st)))*exp(-25.*length(fract(st)-.5));
   float3 fire=float3(1.,.34,.075);
   for(int j=0;j<2;j++){
     float2 q=float2(p.x,(p.y+(j==0?0.:1.28*R*exp(-p.x*p.x/(4.*R*R))))*(j==0?5.4:3.3));
     float d=length(q)/R;
     float a=atan2(q.y,q.x)-t*4./pow(max(d,1.),1.5)+d*.74;
     float2 field=float2(9.*d,3.*sin(a)+2.*cos(2.*a));
     float swirl=noise2(field)+.48*noise2(field*2.35)+.25*noise2(field*5.7);
     float energy=smoothstep(1.02,1.5,d)*exp(-.74*max(0.,d-1.6))*(.32+swirl*swirl);
     col+=mix(fire,float3(1.,.87,.63),exp(-max(0.,d-1.4)*2.))*energy*(.95+.45*cos(a+d*.3))*(j==0?1.:.53)*growing;
   }
   col+=fire*.15*exp(-2.*(horizon-1.))*growing;
 }
 col+=float3(1.,.76,.46)*exp(-abs(horizon-1.04)*33.)*growing*1.6;
 float shock=max(0.,t-2.42);
 col+=float3(.41,.6,1.)*exp(-abs(r-.82*sqrt(shock))*65.-shock*3.)*smoothstep(.0,.11,shock);
 return float4(1.-exp(-col),1);
}
vertex V shard(uint i [[vertex_id]],uint id [[instance_id]],constant float4 &u [[buffer(0)]]){
 float2 grid=u.zw;
 float2 cell=float2(id%uint(grid.x),id/uint(grid.x));
 float2 corners[6]={float2(0,0),float2(1,0),float2(0,1),float2(1,0),float2(1,1),float2(0,1)};
 float2 corner=corners[i]-.5;
 float2 scale=float2(u.y,1);
 float2 src=((cell+.5)/grid-.5)*scale;
 float a=rnd(cell),b=rnd(cell+12.),c=rnd(cell+23.);
 float t=u.x;
 float fall=smoothstep(.13+.64*length(src)+.26*a,2.28+.15*b,t);
 float eject=max(0.,t-2.42-.22*b);
 float back=smoothstep(3.21+.53*a,5.6+.32*c,t);
 float3 axis=float3(cos(a*6.283),sin(a*6.283),0);
 axis.z=b*2.-1.;axis=normalize(axis);
 float3 blast=axis*(.32+1.06*c)*(1.-exp(-3.2*eject));
 blast.y+=.072*eject*eject;
 float2 loc=rot(src,fall*fall*(5.+4.*b))*(1.-fall);
 loc+=blast.xy/max(.43,1.-blast.z*.58);
 loc=mix(loc,src,back)+sin(back*3.14159)*.13*rot(src,1.57);
 float hot=fall*(1.-back);
 float size=mix(1.008,.12+.57*c,hot);
 float2 delta=rot(corner*scale/grid,hot*(3.+a*8.))*size;
 float2 uv=(cell+.5+corner)/grid;
 float fade=1.-smoothstep(.80,1.,fall)*(1.-smoothstep(0.,.16,eject));
 return {float4((loc+delta)/scale*float2(2,-2),0,1),uv,hot,fade};
}
fragment float4 pigment(V f [[stage_in]],texture2d<float> tex [[texture(0)]]){
 constexpr sampler s(filter::linear,address::clamp_to_edge);
 float3 base=tex.sample(s,f.uv).rgb;
 float3 plasma=mix(float3(1.,.38,.08),float3(.34,.74,1.),smoothstep(.26,.65,f.uv.x));
 return float4(mix(base,plasma+.32*base,f.heat*.86),f.fade);
}
"""

    init?(host:UIView, region:CGRect, moderate:Bool, rate:Int) {
        guard let gpu = MTLCreateSystemDefaultDevice(), let queue = gpu.makeCommandQueue(),
              let library = try? gpu.makeLibrary(source:Self.source, options:nil) else { return nil }
        func pass(_ vertex:String,_ fragment:String) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name:vertex)
            d.fragmentFunction = library.makeFunction(name:fragment)
            let attachment = d.colorAttachments[0]!
            attachment.pixelFormat = .bgra8Unorm
            attachment.isBlendingEnabled = true
            attachment.sourceRGBBlendFactor = .sourceAlpha
            attachment.destinationRGBBlendFactor = .oneMinusSourceAlpha
            return try? gpu.makeRenderPipelineState(descriptor:d)
        }
        guard let first = pass("sky","lens"),let second = pass("shard","pigment") else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(2,UIScreen.main.scale)
        format.opaque = true
        let shot = UIGraphicsImageRenderer(size:region.size,format:format).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin:.zero,size:region.size))
            context.cgContext.translateBy(x:-region.minX,y:-region.minY)
            host.layer.render(in:context.cgContext)
        }
        guard let cg = shot.cgImage,let texture = try? MTKTextureLoader(device:gpu).newTexture(cgImage:cg,options:[.SRGB:false]) else { return nil }
        self.queue = queue
        self.skyPass = first
        self.dustPass = second
        self.pixels = texture
        self.reduced = moderate || ProcessInfo.processInfo.isLowPowerModeEnabled
        super.init(frame:region,device:gpu)
        self.speed = Float(rate)/100
        isUserInteractionEnabled = false
        preferredFramesPerSecond = reduced ? 30 : 60
        alpha = 0
        delegate = self
    }
    required init(coder:NSCoder) { fatalError() }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize) {}
    var didComplete: (() -> Void)?
    func finish() {
        isPaused = true
        delegate = nil
        removeFromSuperview()
    }
    func draw(in view:MTKView) {
        let now = CACurrentMediaTime()
        if began == nil { began = now }
        let t = Float(now-(began ?? now))*speed
        guard window != nil,!UIAccessibility.isReduceMotionEnabled else { finish();return }
        if t >= 6.2 { didComplete?(); didComplete = nil; finish(); return }
        guard let target = currentRenderPassDescriptor, let surface = currentDrawable,
              let cmd = queue.makeCommandBuffer(),let encoder = cmd.makeRenderCommandEncoder(descriptor:target) else { finish();return }
        let ratio = Float(bounds.width/max(1,bounds.height))
        let nx = reduced ? 96 : 196
        let ny = max(1,Int(Float(nx)/ratio))
        var u = SIMD4<Float>(t,ratio,Float(nx),Float(ny))
        encoder.setRenderPipelineState(skyPass)
        encoder.setFragmentBytes(&u,length:16,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        encoder.setRenderPipelineState(dustPass)
        encoder.setVertexBytes(&u,length:16,index:0)
        encoder.setFragmentTexture(pixels,index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:nx*ny)
        encoder.endEncoding()
        cmd.present(surface)
        cmd.commit()
        alpha = CGFloat(max(0,min(1,min(t*6,(6.2-t)*4)))) * (reduced ? 0.62 : 1)
    }
}
// A single profile instance may be laid out and polled many times.
@MainActor
private final class VisitPanel: NSObject {
    private let button = UIButton(type:.system)
    private weak var screen: UIViewController?
    private weak var detail: UIViewController?
    private var visitors = [VisitRecord]()
    private var entries = [Int]()
    private var account = "", peer = "", event = UUID().uuidString
    private var sent = false, pending = false
    private var nextRead: TimeInterval = 0
    private var timer: Timer?
    override init() {
        super.init()
        button.layer.cornerRadius = 16
        button.backgroundColor = .secondarySystemBackground
        button.titleLabel?.font = .systemFont(ofSize:14, weight:.medium)
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.addTarget(self,action:#selector(showHistory),for:.touchUpInside)
        NotificationCenter.default.addObserver(self,selector:#selector(clear),name:UIApplication.willResignActiveNotification,object:nil)
    }
    deinit {
        timer?.invalidate()
        DispatchQueue.main.async { [button] in
            button.removeFromSuperview()
        }
    }
    @objc private func clear() {
        entries.removeAll()
        visitors.removeAll()
        nextRead = 0
        button.removeFromSuperview()
        detail?.dismiss(animated:false)
    }
    func update(_ host:UIView, _ account:String, _ peer:String) {
        if self.account != account || self.peer != peer {
            clear()
            self.account = account
            self.peer = peer
            event = UUID().uuidString
            sent = false
            pending = false
        }
        timer?.invalidate()
        guard host.window != nil, !peer.isEmpty else { clear(); return }
        timer = Timer.scheduledTimer(withTimeInterval:0.75,repeats:true) { [weak self,weak host] _ in
            guard let host = host else { return }
            DispatchQueue.main.async { [weak self,weak host] in
                guard let host = host else { return }
                self?.poll(host)
            }
        }
    }
    private func poll(_ host:UIView) {
        guard UIApplication.shared.applicationState == .active, EyeGramAccess.shared.isCurrent(account),
              let window = host.window, let header = host.superview,
              !header.isHidden, header.alpha > 0.1, header.convert(header.bounds,to:window).intersects(window.bounds)
        else { clear(); return }
        var node:UIResponder? = header
        while let current = node, !(current is UIViewController) { node = current.next }
        guard let vc = node as? UIViewController, vc.viewIfLoaded?.window === window else { clear(); return }
        if let presented = vc.presentedViewController, presented !== detail { clear(); return }
        screen = vc
        let prefs = UserDefaults.standard
        let role = prefs.string(forKey:"EyeGram.Admin." + account + ".role")
        let admin = role == "admin"
        if !admin {
            if button.superview != nil || detail != nil { clear() }
            guard account != peer, role == "user", !sent, prefs.bool(forKey:"EyeGram.ShareVisits." + account) else { return }
        }
        let now = ProcessInfo.processInfo.systemUptime
        guard !pending, now >= nextRead else { return }
        nextRead = now + (admin ? 20 : 6)
        pending = true
        let ticket = event
        EyeGramAccess.shared.activity(account,admin ? (account == peer ? "visitors" : "history") : "visit",peer:peer,event:ticket) { [weak self,weak vc,weak host] result in
            guard let self = self, self.event == ticket else { return }
            self.pending = false
            if !admin { self.sent = result?["ok"] as? Bool == true; return }
            guard let vc = vc, host?.window != nil, UIApplication.shared.applicationState == .active,
                  EyeGramAccess.shared.isCurrent(self.account),
                  prefs.string(forKey:"EyeGram.Admin." + self.account + ".role") == "admin",
                  let payload = result else { self.clear(); self.nextRead = now+20; return }
            if self.account == self.peer {
                guard let rows = payload["visitors"] as? [[String:Any]] else { self.clear(); self.nextRead = now+20; return }
                self.visitors = rows.compactMap { VisitRecord($0) }
                let people = Set(self.visitors.map { $0.id }).count
                self.button.setTitle("Гости за 24 ч · \(people)    Посещения · \(self.visitors.count)  ›",for:.normal)
                if let nav = self.detail as? UINavigationController, let list = nav.topViewController as? VisitList {
                    list.records = self.visitors
                }
            } else {
                guard let times = payload["entries"] as? [Int], !times.isEmpty else { self.clear(); self.nextRead = now+20; return }
                self.entries = times
                self.button.setTitle("Входы в EyeGram за 48 ч · \(times.count)  ›",for:.normal)
            }
            if self.button.superview == nil {
                let b = self.button
                vc.view.addSubview(b)
                b.translatesAutoresizingMaskIntoConstraints = false
                let guide = vc.view.safeAreaLayoutGuide
                NSLayoutConstraint.activate([b.leadingAnchor.constraint(equalTo:guide.leadingAnchor,constant:16),
                  b.trailingAnchor.constraint(equalTo:guide.trailingAnchor,constant:-16),
                  b.bottomAnchor.constraint(equalTo:guide.bottomAnchor,constant:-8),b.heightAnchor.constraint(equalToConstant:44)])
            }
        }
    }
    @objc private func showHistory() {
        guard let screen = screen, screen.presentedViewController == nil,
              EyeGramAccess.shared.isCurrent(account),
              UserDefaults.standard.string(forKey:"EyeGram.Admin." + account + ".role") == "admin" else { clear(); return }
        if account == peer {
            let list = VisitList(style:.grouped)
            list.records = visitors
            let nav = UINavigationController(rootViewController:list)
            detail = nav
            screen.present(nav,animated:true)
            return
        }
        let f = DateFormatter()
        f.dateFormat = "dd.MM  HH:mm:ss"
        let lines = entries.map { f.string(from:Date(timeIntervalSince1970:Double($0))) }
        let alert = UIAlertController(title:"Входы в EyeGram · 48 часов",message:lines.isEmpty ? "Нет данных" : lines.joined(separator:"\n"),preferredStyle:.alert)
        alert.addAction(UIAlertAction(title:"Закрыть",style:.cancel))
        detail = alert
        screen.present(alert,animated:true)
    }
}

private struct VisitRecord {
    let id: Int
    let label: String
    let date: Date
    init?(_ row: [String:Any]) {
        guard let id = row["id"] as? Int, let stamp = row["stamp"] as? Int else { return nil }
        self.id = id
        let name = (row["display_name"] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
        let handle = (row["username"] as? String ?? "").trimmingCharacters(in:CharacterSet(charactersIn:"@ "))
        let parts = [name, handle.isEmpty ? "" : "@" + handle].filter { !$0.isEmpty }
        self.label = parts.isEmpty ? "Пользователь EyeGram" : parts.joined(separator:" · ")
        self.date = Date(timeIntervalSince1970:Double(stamp))
    }
}
private final class VisitList: UITableViewController {
    var records = [VisitRecord]() {
        didSet { if isViewLoaded { tableView.reloadData() } }
    }
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "dd.MM  HH:mm:ss"
        return f
    }()
    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Гости профиля"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem:.done,target:self,action:#selector(closeList))
        tableView.allowsSelection = false
    }
    @objc private func closeList() { dismiss(animated:true) }
    override func tableView(_ tableView:UITableView,titleForHeaderInSection section:Int) -> String? {
        return records.isEmpty ? "За последние 24 часа нет записей" : "Последние 24 часа · местное время"
    }
    override func tableView(_ tableView:UITableView,numberOfRowsInSection section:Int) -> Int { records.count }
    override func tableView(_ tableView:UITableView,cellForRowAt indexPath:IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier:"visitor") ?? UITableViewCell(style:.subtitle,reuseIdentifier:"visitor")
        let record = records[indexPath.row]
        cell.textLabel?.text = record.label
        cell.detailTextLabel?.text = "EyeGram №\(record.id)   ·   " + formatter.string(from:record.date)
        cell.detailTextLabel?.textColor = .secondaryLabel
        return cell
    }
}
