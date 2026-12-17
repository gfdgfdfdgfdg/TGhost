import UIKit
import SwiftUI
import SceneKit

// EyeGram-owned surfaces only. Telegram chooses its own message and peer colors.
enum EGOrbit {
    static let preference = "EyeGram.Orbit.appearance"
    static var mode: Int { UserDefaults.standard.integer(forKey: preference) }
    static var style: UIUserInterfaceStyle { mode == 1 ? .light : (mode == 2 ? .dark : .unspecified) }
    static var reduce: Bool { UIAccessibility.isReduceMotionEnabled || ProcessInfo.processInfo.isLowPowerModeEnabled }
    static func color(_ light:Int,_ dark:Int) -> UIColor {
        UIColor { traits in
            let rgb = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat(rgb >> 16)/255,green:CGFloat((rgb >> 8) & 255)/255,blue:CGFloat(rgb & 255)/255,alpha:1)
        }
    }
    static let accent = color(0x245AD6,0x8CB5FF)
    static let primary = color(0x2258D4,0x2258D4)
    static let canvas = color(0xF5F5F7,0x0B0B0D)
    static let surface = color(0xFFFFFF,0x141416)
    static let raised = color(0xFAFAFC,0x1C1C20)
    static let text = color(0x17171A,0xF5F5F7)
    static let muted = color(0x666670,0xA1A1AA)
    static let separator = UIColor.label.withAlphaComponent(0.08)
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
        controller.tableView.separatorColor = separator
        controller.tableView.rowHeight = UITableView.automaticDimension
        controller.tableView.estimatedRowHeight = 62
    }
    static func cell(_ cell:UITableViewCell) {
        cell.backgroundColor = surface
        cell.textLabel?.textColor = text
        cell.textLabel?.font = .preferredFont(forTextStyle:.body)
        cell.detailTextLabel?.font = .preferredFont(forTextStyle:.subheadline)
        cell.detailTextLabel?.textColor = muted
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
            style.baseBackgroundColor = primary ? EGOrbit.primary : nil
            button.configuration = style
        } else {
            button.backgroundColor = primary ? EGOrbit.primary : surface
            if primary { button.setTitleColor(.white,for:.normal) }
            button.layer.cornerRadius = radius
            button.layer.cornerCurve = .continuous
            button.layer.borderWidth = 0
        }
        if #available(iOS 13.4,*) { button.isPointerInteractionEnabled = true }
    }
    static func splash(_ controller:UIViewController, stack:UIStackView, button:UIButton) {
        controller.overrideUserInterfaceStyle = style
        let sky = EGOrbitSky(frame:controller.view.bounds)
        sky.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        controller.view.insertSubview(sky,at:0)
        let badge = EGOrbitFace(frame:.zero)
        badge.expression(1)
        badge.heightAnchor.constraint(equalToConstant:108).isActive = true
        stack.insertArrangedSubview(badge,at:0)
        EGOrbit.button(button,primary:true)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant:48).isActive = true
        enter(stack)
    }
}

final class EGOrbitSky: UIView {
    override init(frame:CGRect) {
        super.init(frame:frame)
        backgroundColor = EGOrbit.canvas
        isUserInteractionEnabled = false
    }
    required init?(coder:NSCoder) { return nil }
}

private struct EGBackdrop:UIViewRepresentable {
    func makeUIView(context:Context) -> EGOrbitSky { EGOrbitSky(frame:.zero) }
    func updateUIView(_ uiView:EGOrbitSky,context:Context) {}
}
extension SwiftUI.View {
    @ViewBuilder func orbitList() -> some SwiftUI.View {
        if #available(iOS 16.0,*) {
            self.listStyle(.insetGrouped).scrollContentBackground(.hidden).background(EGBackdrop().ignoresSafeArea()).tint(Color(EGOrbit.accent))
        } else {
            self.listStyle(GroupedListStyle()).accentColor(Color(EGOrbit.accent))
        }
    }
    @ViewBuilder func orbitSurface() -> some SwiftUI.View {
        if #available(iOS 26.0,*), !UIAccessibility.isReduceTransparencyEnabled {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius:EGOrbit.radius,style:.continuous))
        } else if #available(iOS 15.0,*), !UIAccessibility.isReduceTransparencyEnabled {
            self.background(.regularMaterial,in:RoundedRectangle(cornerRadius:EGOrbit.radius,style:.continuous))
        } else {
            self.background(Color(UIColor.secondarySystemGroupedBackground)).cornerRadius(EGOrbit.radius)
        }
    }
}

// Three sculpted expressions share one head, camera and studio lighting rig.
final class EGOrbitFace: UIView {
    private let render = SCNView(frame:.zero)
    private let rig = SCNNode()
    private var expressions = [SCNNode]()
    private var mood = 0
    func expression(_ value:Int) {
        mood = max(0,min(2,value))
        for (i,node) in expressions.enumerated() { node.isHidden = i != mood }
        accessibilityLabel = ["Влюблённый","Улыбка","Восторг"][mood] + " · EyeGram"
        render.setNeedsDisplay()
    }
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
        expression(0)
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
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.29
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
        light(.ambient,470,.white,SCNVector3Zero)
        light(.omni,850,UIColor(red:1,green:0.91,blue:0.77,alpha:1),SCNVector3(-3,4,4))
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
        material(porcelain,UIColor(red:1,green:0.71,blue:0.115,alpha:1))
        face.geometry = porcelain
        // Author curves in 100-unit space. Tessellating the old fractional
        // paths at the default flatness collapsed the mouth and heart lobes.
        func shape(_ path:UIBezierPath, _ color:UIColor, depth:CGFloat=9) -> SCNNode {
            path.flatness = 0.12
            path.close()
            let geo = SCNShape(path:path,extrusionDepth:depth)
            geo.chamferRadius = depth*0.31
            material(geo,color)
            let result = SCNNode(geometry:geo)
            result.scale = SCNVector3(0.01,0.01,0.01)
            return result
        }
        let heart = UIBezierPath()
        heart.move(to:CGPoint(x:0,y:-25))
        heart.addCurve(to:CGPoint(x:-28,y:8),controlPoint1:CGPoint(x:-8,y:-19),controlPoint2:CGPoint(x:-28,y:-6))
        heart.addCurve(to:CGPoint(x:0,y:18),controlPoint1:CGPoint(x:-28,y:25),controlPoint2:CGPoint(x:-10,y:31))
        heart.addCurve(to:CGPoint(x:28,y:8),controlPoint1:CGPoint(x:10,y:31),controlPoint2:CGPoint(x:28,y:25))
        heart.addCurve(to:CGPoint(x:0,y:-25),controlPoint1:CGPoint(x:28,y:-6),controlPoint2:CGPoint(x:8,y:-19))
        let brown = UIColor(red:0.24,green:0.085,blue:0.04,alpha:1)
        let ruby = UIColor(red:0.96,green:0.04,blue:0.16,alpha:1)
        for style in 0...2 {
            let group = SCNNode()
            face.addChildNode(group)
            expressions.append(group)
            for side:Float in [-1,1] {
                let eye:SCNNode
                if style == 0 {
                    eye = shape(heart,ruby,depth:13)
                } else if style == 1 {
                    let lens = SCNSphere(radius:0.144)
                    material(lens,brown)
                    eye = SCNNode(geometry:lens)
                    eye.scale = SCNVector3(0.87,1.34,0.6)
                    let pearl = SCNSphere(radius:0.034)
                    material(pearl,.white)
                    let glint = SCNNode(geometry:pearl)
                    glint.position = SCNVector3(-0.035,0.047,0.135)
                    eye.addChildNode(glint)
                } else {
                    let arch = UIBezierPath()
                    arch.move(to:CGPoint(x:-20,y:-4))
                    arch.addCurve(to:CGPoint(x:20,y:-4),controlPoint1:CGPoint(x:-18,y:23),controlPoint2:CGPoint(x:18,y:23))
                    arch.addQuadCurve(to:CGPoint(x:-20,y:-4),controlPoint:CGPoint(x:0,y:13))
                    eye = shape(arch,brown)
                }
                eye.position = SCNVector3(side*0.405,0.22,0.895)
                eye.eulerAngles = SCNVector3(-0.21,side*0.42,side*0.12)
                group.addChildNode(eye)
            }
            let mouth = UIBezierPath()
            mouth.move(to:CGPoint(x:-36,y:9))
            mouth.addQuadCurve(to:CGPoint(x:36,y:9),controlPoint:CGPoint(x:0,y:style == 1 ? -17 : 1))
            let low:CGFloat = style == 1 ? -21 : -36
            mouth.addCurve(to:CGPoint(x:-36,y:9),controlPoint1:CGPoint(x:26,y:low),controlPoint2:CGPoint(x:-26,y:low))
            let lips = shape(mouth,brown,depth:8)
            lips.position = SCNVector3(0,-0.295,0.942)
            lips.eulerAngles.x = 0.32
            group.addChildNode(lips)
            if style != 1 {
                let tongue = SCNSphere(radius:0.17)
                material(tongue,UIColor(red:1,green:0.32,blue:0.32,alpha:1))
                let tip = SCNNode(geometry:tongue)
                tip.scale = SCNVector3(1,0.38,0.16)
                tip.position = SCNVector3(0,-0.454,0.956)
                tip.eulerAngles.x = 0.32
                group.addChildNode(tip)
            }
        }
        expression(mood)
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
        rig.position = SCNVector3Zero
        rig.eulerAngles = SCNVector3Zero
        rig.scale = SCNVector3(1,1,1)
        face.eulerAngles = SCNVector3Zero
        face.scale = SCNVector3(1,1,1)
        guard active else { render.setNeedsDisplay(); return }
        func ease(_ action:SCNAction) -> SCNAction { action.timingMode = .easeInEaseOut; return action }
        let rise = ease(.moveBy(x:0,y:0.085,z:0,duration:1.85))
        rig.runAction(.repeatForever(.sequence([rise,rise.reversed()])))
        let breathe = ease(.scale(to:1.027,duration:1.85))
        face.runAction(.repeatForever(.sequence([breathe,ease(.scale(to:1,duration:1.85))])))
        let turn = ease(.rotateBy(x:0.07,y:0.19,z:-0.07,duration:2.4))
        face.runAction(.repeatForever(.sequence([turn,turn.reversed()])))
    }
    @objc private func react() {
        expression((mood+1)%3)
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
    let mood:Int
    func makeUIView(context:Context) -> EGOrbitFace { let badge = EGOrbitFace(frame:.zero); badge.expression(mood); return badge }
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
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:10) {
                EGFaceBadge(mood:premium ? 0 : 1).id(premium).frame(width:74,height:80)
                VStack(alignment:.leading,spacing:5) {
                    Text(premium ? "EyeGram Premium" : "EyeGram").font(.headline)
                    Text(identity).font(.footnote).foregroundColor(Color(EGOrbit.muted))
                    Text("Сегодня · " + String(minutes) + " мин").font(.footnote).foregroundColor(Color(EGOrbit.muted))
                }.fixedSize(horizontal:false,vertical:true)
            }
            Picker("Тема интерфейса",selection:$appearance) {
                Text("Авто").tag(0)
                Text("Светлая").tag(1)
                Text("Тёмная").tag(2)
            }.pickerStyle(SegmentedPickerStyle())
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading)
         .background(Color(EGOrbit.surface)).cornerRadius(EGOrbit.radius)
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
                else { Image(systemName:"checkmark") }
                Text(busy ? "Подождите…" : "Применить").font(.headline)
            }.frame(maxWidth:.infinity,minHeight:48).foregroundColor(.white)
             .background(Color(EGOrbit.primary))
             .clipShape(Capsule()).opacity(enabled || busy ? 1 : 0.55)
        }.buttonStyle(EGOrbitPress())
    }
}

final class EGMenuHalo: UIView {
    private let mascot = EGOrbitFace(frame:.zero)
    override init(frame:CGRect) {
        super.init(frame:frame)
        mascot.expression(2)
        addSubview(mascot)
    }
    required init?(coder:NSCoder) { return nil }
    override func layoutSubviews() {
        super.layoutSubviews()
        mascot.frame = bounds
    }
}
