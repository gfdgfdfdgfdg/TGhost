import UIKit
import SwiftUI
import SceneKit

// EyeGram-owned surfaces only. Telegram chooses its own message and peer colors.
enum EGOrbit {
    static let preference = "EyeGram.Orbit.appearance"
    static var mode: Int { UserDefaults.standard.integer(forKey: preference) }
    static var style: UIUserInterfaceStyle { mode == 1 ? .light : (mode == 2 ? .dark : .unspecified) }
    static var reduce: Bool { UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled }
    static let accent = UIColor { $0.userInterfaceStyle == .dark ? UIColor(red:0.57,green:0.82,blue:1,alpha:1) : UIColor(red:0.03,green:0.32,blue:0.73,alpha:1) }
    static let surface = UIColor { traits in
        let solid = UIAccessibility.isReduceTransparencyEnabled || traits.accessibilityContrast == .high
        return traits.userInterfaceStyle == .dark
          ? UIColor(red:0.094,green:0.129,blue:0.212,alpha:solid ? 1 : 0.79)
          : UIColor(white:1,alpha:solid ? 1 : 0.81)
    }
    static let radius: CGFloat = 20
    static let duration = 0.34
    static func enter(_ view:UIView) {
        guard !reduce else { return }
        view.alpha = 0
        view.transform = CGAffineTransform(translationX:0,y:8).scaledBy(x:0.985,y:0.985)
        UIView.animate(withDuration:duration,delay:0,usingSpringWithDamping:0.84,initialSpringVelocity:0.4,
            options:[.allowUserInteraction,.beginFromCurrentState],animations:{ view.alpha = 1; view.transform = .identity })
    }
    static func styleTable(_ controller:UITableViewController) {
        controller.overrideUserInterfaceStyle = style
        controller.navigationController?.overrideUserInterfaceStyle = style
        controller.navigationController?.navigationBar.tintColor = accent
        controller.tableView.backgroundView = EGOrbitSky(frame:.zero)
        controller.tableView.backgroundColor = .clear
        controller.tableView.tintColor = accent
        controller.tableView.separatorColor = .separator
        controller.tableView.rowHeight = UITableView.automaticDimension
        controller.tableView.estimatedRowHeight = 62
    }
    static func cell(_ cell:UITableViewCell) {
        cell.backgroundColor = surface
        cell.textLabel?.font = .preferredFont(forTextStyle:.body)
        cell.detailTextLabel?.font = .preferredFont(forTextStyle:.subheadline)
        cell.detailTextLabel?.textColor = .secondaryLabel
        for label in [cell.textLabel,cell.detailTextLabel] {
            label?.adjustsFontForContentSizeCategory = true
            label?.numberOfLines = 0
        }
        let selection = UIView()
        selection.backgroundColor = accent.withAlphaComponent(0.18)
        cell.selectedBackgroundView = selection
    }
    static func button(_ button:UIButton, primary:Bool = false) {
        button.tintColor = accent
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.font = .preferredFont(forTextStyle:.headline)
        if #available(iOS 26.0,*), !UIAccessibility.isReduceTransparencyEnabled {
            let title = button.title(for:.normal)
            var style: UIButton.Configuration = primary ? .prominentGlass() : .glass()
            style.title = title
            style.baseBackgroundColor = primary ? UIColor.systemBlue : nil
            button.configuration = style
        } else {
            button.backgroundColor = primary ? UIColor.systemBlue : surface
            if primary { button.setTitleColor(.white,for:.normal) }
            button.layer.cornerRadius = radius
            button.layer.cornerCurve = .continuous
            button.layer.borderWidth = 0.75
            button.layer.borderColor = UIColor.white.withAlphaComponent(0.28).cgColor
        }
        if #available(iOS 13.4,*) { button.isPointerInteractionEnabled = true }
    }
    static func splash(_ controller:UIViewController, stack:UIStackView, button:UIButton) {
        controller.overrideUserInterfaceStyle = style
        let sky = EGOrbitSky(frame:controller.view.bounds)
        sky.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        controller.view.insertSubview(sky,at:0)
        let badge = EGOrbitFace(frame:.zero)
        badge.heightAnchor.constraint(equalToConstant:108).isActive = true
        stack.insertArrangedSubview(badge,at:0)
        EGOrbit.button(button,primary:true)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant:48).isActive = true
        enter(stack)
    }
}

final class EGOrbitSky: UIView {
    private let sky = CAGradientLayer()
    private let lights = [CAGradientLayer(),CAGradientLayer()]
    override init(frame:CGRect) {
        super.init(frame:frame)
        isUserInteractionEnabled = false
        layer.addSublayer(sky)
        for light in lights {
            layer.addSublayer(light)
            light.type = .radial
            light.startPoint = CGPoint(x:0.5,y:0.5)
            light.endPoint = CGPoint(x:1,y:1)
        }
        clipsToBounds = true
        recolor()
    }
    required init?(coder:NSCoder) { return nil }
    override func traitCollectionDidChange(_ previousTraitCollection:UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        recolor()
    }
    private func recolor() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let stops: [Int] = dark ? [0x080D1C,0x151C37,0x080E18] : [0xEBF4FF,0xF5F5FD,0xDDECFB]
        sky.colors = stops.map { (n:Int) -> CGColor in
            let red = CGFloat(n >> 16) / 255.0
            let green = CGFloat((n >> 8) & 255) / 255.0
            let blue = CGFloat(n & 255) / 255.0
            return UIColor(red:red,green:green,blue:blue,alpha:1).cgColor
        }
        for (index,color) in [UIColor.systemBlue,.systemPurple].enumerated() {
            lights[index].colors = [color.withAlphaComponent(dark ? 0.29 : 0.13).cgColor,color.withAlphaComponent(0).cgColor]
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sky.frame = bounds
        let d = min(780,max(bounds.width,bounds.height * 0.72))
        lights[0].frame = CGRect(x:-0.52*d,y:-0.44*d,width:d,height:d)
        lights[1].frame = CGRect(x:bounds.width-0.64*d,y:bounds.height*0.36,width:d,height:d)
        CATransaction.commit()
    }
}

private struct EGBackdrop:UIViewRepresentable {
    func makeUIView(context:Context) -> EGOrbitSky { EGOrbitSky(frame:.zero) }
    func updateUIView(_ uiView:EGOrbitSky,context:Context) {}
}
extension SwiftUI.View {
    @ViewBuilder func orbitList() -> some SwiftUI.View {
        if #available(iOS 16.0,*) {
            self.scrollContentBackground(.hidden).background(EGBackdrop().ignoresSafeArea()).tint(Color(EGOrbit.accent))
        } else {
            self.accentColor(Color(EGOrbit.accent))
        }
    }
    @ViewBuilder func orbitSurface() -> some SwiftUI.View {
        if #available(iOS 26.0,*), !UIAccessibility.isReduceTransparencyEnabled {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius:EGOrbit.radius,style:.continuous))
        } else if #available(iOS 15.0,*), !UIAccessibility.isReduceTransparencyEnabled {
            self.background(.regularMaterial,in:RoundedRectangle(cornerRadius:EGOrbit.radius,style:.continuous))
                .overlay(RoundedRectangle(cornerRadius:EGOrbit.radius).stroke(Color.white.opacity(0.26),lineWidth:1))
        } else {
            self.background(Color(UIColor.secondarySystemGroupedBackground)).cornerRadius(EGOrbit.radius)
        }
    }
}

// Original miniature: ceramic sun, crowned enamel hearts and a tilted orbital ring.
final class EGOrbitFace: UIView {
    private let render = SCNView(frame:.zero)
    private let rig = SCNNode()
    private let ring = SCNNode()
    private let face = SCNNode()
    private var built = false
    private var resting = false
    private var hovered = false
    private var visibilityCheck:Timer?
    private var running:Bool?
    deinit { visibilityCheck?.invalidate() }
    override init(frame:CGRect) {
        super.init(frame:frame)
        isAccessibilityElement = true
        accessibilityLabel = "Спутник EyeGram"
        accessibilityTraits = .button
        accessibilityHint = "Показать реакцию"
        render.backgroundColor = .clear
        render.isUserInteractionEnabled = false
        render.antialiasingMode = .multisampling2X
        render.preferredFramesPerSecond = 60
        addSubview(render)
        let tap = UITapGestureRecognizer(target:self,action:#selector(react))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)
        if #available(iOS 13.4,*) { addGestureRecognizer(UIHoverGestureRecognizer(target:self,action:#selector(hover(_:)))) }
        for note in [UIApplication.didBecomeActiveNotification,UIApplication.willResignActiveNotification,
                     UIAccessibility.reduceMotionStatusDidChangeNotification,Notification.Name.NSProcessInfoPowerStateDidChange] {
            NotificationCenter.default.addObserver(self,selector:#selector(changed(_:)),name:note,object:nil)
        }
    }
    required init?(coder:NSCoder) { return nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        let width = min(bounds.width,bounds.height*1.65)
        render.frame = CGRect(x:(bounds.width-width)/2,y:0,width:width,height:bounds.height)
        updateMotion()
    }
    override func accessibilityActivate() -> Bool { react(); return true }
    @objc private func changed(_ note:Notification) {
        resting = note.name == UIApplication.willResignActiveNotification || UIApplication.shared.applicationState != .active
        updateMotion()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        visibilityCheck?.invalidate()
        visibilityCheck = nil
        if window != nil {
            if !built { construct() }
            visibilityCheck = Timer.scheduledTimer(withTimeInterval:0.6,repeats:true) { [weak self] _ in self?.updateMotion() }
        }
        resting = UIApplication.shared.applicationState != .active
        updateMotion()
    }
    private func construct() {
        built = true
        let scene = SCNScene()
        render.scene = scene
        scene.rootNode.addChildNode(rig)
        rig.addChildNode(face)
        rig.addChildNode(ring)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.65
        camera.position = SCNVector3(0,0,6)
        scene.rootNode.addChildNode(camera)
        render.pointOfView = camera
        func light(_ kind:SCNLight.LightType,_ power:CGFloat,_ color:UIColor,_ p:SCNVector3) {
            let node = SCNNode()
            let source = SCNLight()
            source.type = kind
            source.intensity = power
            source.color = color
            node.light = source
            node.position = p
            scene.rootNode.addChildNode(node)
        }
        light(.ambient,360,.white,SCNVector3Zero)
        light(.omni,920,UIColor(red:1,green:0.91,blue:0.77,alpha:1),SCNVector3(-3,4,4))
        light(.omni,1080,UIColor(red:0.54,green:0.74,blue:1,alpha:1),SCNVector3(3,2,-2))
        light(.omni,380,UIColor(red:1,green:0.56,blue:0.49,alpha:1),SCNVector3(1,-4,1))
        func material(_ geo:SCNGeometry,_ color:UIColor) {
            let m = SCNMaterial()
            m.lightingModel = .blinn
            m.diffuse.contents = color
            m.specular.contents = UIColor.white.withAlphaComponent(0.82)
            m.shininess = 0.62
            geo.materials = [m]
        }
        let porcelain = SCNSphere(radius:1)
        porcelain.segmentCount = 56
        material(porcelain,UIColor(red:1,green:0.62,blue:0.065,alpha:1))
        face.geometry = porcelain
        let band = SCNTorus(ringRadius:1.43,pipeRadius:0.036)
        material(band,UIColor(red:0.65,green:0.77,blue:1,alpha:1))
        ring.geometry = band
        ring.eulerAngles = SCNVector3(0.43,0,0.28)
        let pearl = SCNSphere(radius:0.106)
        material(pearl,UIColor.white)
        let satellite = SCNNode(geometry:pearl)
        satellite.position = SCNVector3(1.43,0,0)
        ring.addChildNode(satellite)
        let heart = UIBezierPath()
        heart.move(to:CGPoint(x:0,y:-0.24))
        heart.addCurve(to:CGPoint(x:0,y:0.15),controlPoint1:CGPoint(x:0.49,y:0.08),controlPoint2:CGPoint(x:0.16,y:0.42))
        heart.addCurve(to:CGPoint(x:0,y:-0.24),controlPoint1:CGPoint(x:-0.16,y:0.42),controlPoint2:CGPoint(x:-0.49,y:0.08))
        heart.close()
        for side:Float in [-1,1] {
            let enamel = SCNShape(path:heart,extrusionDepth:0.11)
            enamel.chamferRadius = 0.042
            material(enamel,UIColor(red:0.95,green:0.035,blue:0.17,alpha:1))
            let eye = SCNNode(geometry:enamel)
            eye.position = SCNVector3(side*0.39,0.22,0.92)
            eye.eulerAngles = SCNVector3(-0.2,side*0.32,side*0.12)
            face.addChildNode(eye)
        }
        let mouth = UIBezierPath()
        mouth.move(to:CGPoint(x:-0.31,y:0.06))
        mouth.addQuadCurve(to:CGPoint(x:0.31,y:0.06),controlPoint:CGPoint(x:0,y:0))
        mouth.addCurve(to:CGPoint(x:-0.31,y:0.06),controlPoint1:CGPoint(x:0.23,y:-0.31),controlPoint2:CGPoint(x:-0.23,y:-0.31))
        mouth.close()
        let smile = SCNShape(path:mouth,extrusionDepth:0.05)
        material(smile,UIColor(red:0.23,green:0.05,blue:0.075,alpha:1))
        let lips = SCNNode(geometry:smile)
        lips.position = SCNVector3(0,-0.28,0.96)
        lips.eulerAngles.x = 0.3
        face.addChildNode(lips)
    }
    private func updateMotion() {
        guard built else { return }
        let visible = window.map { convert(bounds,to:$0).intersects($0.bounds) } ?? false
        let active = visible && !resting && !EGOrbit.reduce
        guard running != active else { return }
        running = active
        render.isPlaying = active
        rig.removeAllActions()
        face.removeAllActions()
        ring.removeAllActions()
        ring.childNodes.first?.removeAllActions()
        rig.position = SCNVector3Zero
        rig.eulerAngles = SCNVector3Zero
        rig.scale = SCNVector3(1,1,1)
        face.eulerAngles = SCNVector3Zero
        face.scale = SCNVector3(1,1,1)
        ring.eulerAngles = SCNVector3(0.43,0,0.28)
        guard active else { render.setNeedsDisplay(); return }
        func ease(_ action:SCNAction) -> SCNAction { action.timingMode = .easeInEaseOut; return action }
        let rise = ease(.moveBy(x:0,y:0.085,z:0,duration:1.85))
        rig.runAction(.repeatForever(.sequence([rise,rise.reversed()])))
        let breathe = ease(.scale(to:1.027,duration:1.85))
        face.runAction(.repeatForever(.sequence([breathe,ease(.scale(to:1,duration:1.85))])))
        let turn = ease(.rotateBy(x:0.07,y:0.19,z:-0.07,duration:2.4))
        face.runAction(.repeatForever(.sequence([turn,turn.reversed()])))
        // The ring stays tilted while its satellite moves in the local ring plane.
        if let moon = ring.childNodes.first {
            moon.removeAllActions()
            let revolution = SCNAction.customAction(duration:8) { node,elapsed in
                let t = Float(elapsed) * Float.pi / 4
                node.position = SCNVector3(1.43 * cos(t),0,1.43 * sin(t))
            }
            moon.runAction(.repeatForever(revolution))
        }
    }
    @objc private func react() {
        guard running == true, !EGOrbit.reduce else { return }
        rig.runAction(.sequence([.scale(to:0.93,duration:0.07),.scale(to:1.105,duration:0.19),.scale(to:1,duration:0.24)]),forKey:"react")
    }
    @available(iOS 13.4,*)
    @objc private func hover(_ gr:UIHoverGestureRecognizer) {
        let over = gr.state == .began || gr.state == .changed
        if over && !hovered { react() }
        if running == true {
            let x = over ? min(1,max(-1,gr.location(in:self).x / max(1,bounds.width) * 2 - 1)) : 0
            rig.runAction(.rotateTo(x:0,y:x * 0.26,z:0,duration:0.18),forKey:"tilt")
        }
        hovered = over
    }
}

private struct EGFaceBadge:UIViewRepresentable {
    func makeUIView(context:Context) -> EGOrbitFace { EGOrbitFace(frame:.zero) }
    func updateUIView(_ uiView:EGOrbitFace,context:Context) {}
}
private struct EGOrbitPress:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeBody(configuration:Configuration) -> some SwiftUI.View {
        configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .transaction { transaction in
                transaction.animation = reduced ? nil : .spring(response:0.28,dampingFraction:0.76)
            }
    }
}
private struct EGOrbitIdentity:SwiftUI.View {
    @Binding var appearance:Int
    let premium:Bool
    let identity:String
    let minutes:Int
    var body: some SwiftUI.View {
        VStack(spacing:12) {
            EGFaceBadge().frame(height:106)
            Text(premium ? "EyeGram Premium" : "EyeGram").font(.title).bold()
            Text(identity).font(.subheadline).foregroundColor(.secondary)
            Text("Сегодня в EyeGram · " + String(minutes) + " мин").font(.footnote)
            Picker("Тема интерфейса",selection:$appearance) {
                Text("Авто").tag(0)
                Text("Светлая").tag(1)
                Text("Тёмная").tag(2)
            }.pickerStyle(SegmentedPickerStyle())
        }.padding(16).frame(maxWidth:.infinity).orbitSurface()
    }
}
private struct EGOrbitAction:SwiftUI.View {
    let busy:Bool
    let action:()->Void
    @Environment(\.isEnabled) private var enabled
    var body:some SwiftUI.View {
        Button(action:action) {
            HStack(spacing:8) {
                if #available(iOS 14.0,*), busy { ProgressView().progressViewStyle(CircularProgressViewStyle(tint:.white)) }
                else { Image(systemName:"sparkles") }
                Text(busy ? "Подождите…" : "Применить").font(.headline)
            }.frame(maxWidth:.infinity,minHeight:48).foregroundColor(.white)
             .background(LinearGradient(gradient:Gradient(colors:[Color(red:0.07,green:0.31,blue:0.74),Color(red:0.33,green:0.19,blue:0.76)]),startPoint:.leading,endPoint:.trailing))
             .clipShape(Capsule()).opacity(enabled || busy ? 1 : 0.55)
        }.buttonStyle(EGOrbitPress())
    }
}

final class EGMenuHalo: UIView {
    private let mascot = EGOrbitFace(frame:.zero)
    private let bloom = CAGradientLayer()
    override init(frame:CGRect) {
        super.init(frame:frame)
        bloom.type = .radial
        bloom.colors = [UIColor.systemBlue.withAlphaComponent(0.24).cgColor, UIColor.systemIndigo.withAlphaComponent(0).cgColor]
        bloom.startPoint = CGPoint(x:0.5,y:0.5)
        bloom.endPoint = CGPoint(x:1,y:1)
        layer.addSublayer(bloom)
        addSubview(mascot)
    }
    required init?(coder:NSCoder) { return nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        bloom.frame = bounds
        mascot.frame = bounds
    }
}
