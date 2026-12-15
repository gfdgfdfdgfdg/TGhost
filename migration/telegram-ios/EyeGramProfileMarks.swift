import UIKit

private final class EyeGramMark: UIView {
    private let sheen = CAGradientLayer()
    private let outline = CAShapeLayer()
    private var symbol = ""
    private var moderator = false
    private var admin = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        isHidden = true
        isAccessibilityElement = true
        accessibilityTraits = .image
        sheen.colors = [UIColor.clear.cgColor, UIColor.white.withAlphaComponent(0.9).cgColor, UIColor.clear.cgColor]
        sheen.startPoint = CGPoint(x: 0, y: 0.35)
        sheen.endPoint = CGPoint(x: 1, y: 0.65)
        layer.addSublayer(sheen)
        layer.mask = outline
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: UIApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(stop), name: UIApplication.willResignActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ role: String?) {
        admin = role == "admin"
        moderator = role == "moderator"
        isHidden = role == nil
        accessibilityLabel = admin ? "Администратор EyeGram" : (moderator ? "Модератор EyeGram" : "Пользователь EyeGram")
        symbol = role == "developer" ? "</>" : (role == "early" ? "★" : "")
        if role == "support" { symbol = "♥"; accessibilityLabel = "Финансовая поддержка EyeGram" }
        if role == "developer" { accessibilityLabel = "Разработчик EyeGram" }
        if role == "early" { accessibilityLabel = "Ранний пользователь EyeGram" }
        setNeedsLayout()
        setNeedsDisplay()
        refresh()
    }

    override func didMoveToWindow() { super.didMoveToWindow(); refresh() }
    @objc private func stop() { sheen.removeAllAnimations(); sheen.isHidden = true }
    @objc private func refresh() {
        stop()
        guard window != nil, admin, !isHidden, !UIAccessibility.isReduceMotionEnabled,
              UIApplication.shared.applicationState == .active else { return }
        sheen.isHidden = false
        let sweep = CAKeyframeAnimation(keyPath: "transform.translation.x")
        sweep.values = [-24, 32, 32]
        sweep.keyTimes = [0, 0.38, 1]
        sweep.duration = 3.2
        sweep.repeatCount = .infinity
        sheen.add(sweep, forKey: "sweep")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let path = UIBezierPath()
        if admin {
            path.move(to: CGPoint(x:12,y:1))
            path.addLine(to: CGPoint(x:22,y:5))
            path.addLine(to: CGPoint(x:22,y:11))
            path.addQuadCurve(to: CGPoint(x:12,y:23), controlPoint: CGPoint(x:22,y:19))
            path.addQuadCurve(to: CGPoint(x:2,y:11), controlPoint: CGPoint(x:2,y:19))
            path.addLine(to: CGPoint(x:2,y:5))
            path.close()
        } else { path.append(UIBezierPath(ovalIn: CGRect(x:1,y:1,width:22,height:22))) }
        path.apply(CGAffineTransform(scaleX: bounds.width/24, y: bounds.height/24))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outline.frame = bounds
        outline.path = path.cgPath
        sheen.bounds = CGRect(x: 0, y: 0, width: 12, height: bounds.height)
        sheen.position = CGPoint(x: 0, y: bounds.midY)
        CATransaction.commit()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.scaleBy(x: bounds.width/24, y: bounds.height/24)
        let colors: [Int] = admin ? [0xfff09b,0xffae39,0xe34a87] : (moderator ? [0xa7ffd5,0x11ac8d,0x175b69] : [0x63e9ff,0x5762ee,0x7932ce])
        let stops = colors.map { value -> CGColor in
            UIColor(red: CGFloat(value >> 16)/255, green: CGFloat((value >> 8) & 255)/255, blue: CGFloat(value & 255)/255, alpha: 1).cgColor
        }
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops as CFArray, locations: nil) {
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x:19,y:24), options: [.drawsAfterEndLocation])
        }
        if !symbol.isEmpty {
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: symbol == "★" || symbol == "♥" ? 16 : 10), .foregroundColor: UIColor.white]
            let text = symbol as NSString
            let size = text.size(withAttributes: attributes)
            text.draw(at: CGPoint(x:12-size.width/2,y:12-size.height/2), withAttributes: attributes)
            return
        }
        let ink = UIColor(red:0.17,green:0.08,blue:0.31,alpha:1)
        if admin {
            ink.setFill()
            ctx.addLines(between: [CGPoint(x:7,y:5),CGPoint(x:10,y:6.6),CGPoint(x:12,y:3.4),
                CGPoint(x:14,y:6.6),CGPoint(x:17,y:5),CGPoint(x:16,y:8),CGPoint(x:8,y:8)])
            ctx.fillPath()
            ctx.translateBy(x:0,y:1.5)
        }
        UIColor.white.setFill()
        ctx.move(to: CGPoint(x:4,y:12))
        ctx.addQuadCurve(to: CGPoint(x:20,y:12), control: CGPoint(x:12,y:2))
        ctx.addQuadCurve(to: CGPoint(x:4,y:12), control: CGPoint(x:12,y:22))
        ctx.fillPath()
        ink.setFill()
        ctx.fillEllipse(in: CGRect(x:8.5,y:8.5,width:7,height:7))
        UIColor.white.setFill()
        ctx.fillEllipse(in: CGRect(x:12,y:9.7,width:2.3,height:2.3))
    }
}

// The header and settings live in separate Bazel modules. Only the settings module handles credentials.
private final class EyeGramProfileMarks: NSObject {
    private let halo = CAGradientLayer()
    private var colors: [CGColor] = []
    private(set) var tint: UIColor?

    private func theme(_ style: String) {
        halo.removeAllAnimations()
        halo.removeFromSuperlayer()
        tint = nil
        let palette: [UIColor]
        switch style {
        case "aurora": palette = [.systemPurple, .systemBlue, .systemTeal]
        case "ocean": palette = [.systemBlue, .systemTeal, .systemIndigo]
        case "sunset": palette = [.systemOrange, .systemPink, .systemPurple]
        default: colors = []; return
        }
        colors = (palette + [palette[0]]).map { $0.cgColor }
        halo.type = .conic
        halo.startPoint = CGPoint(x: 0.5,y: 0.5)
        halo.endPoint = CGPoint(x: 0.5,y: 0)
        halo.colors = colors
        let image = UIGraphicsImageRenderer(size: CGSize(width: 124,height: 32)).image { renderer in
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil) {
                renderer.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x:124,y:0), options: [])
            }
        }
        tint = UIColor(patternImage: image)
    }

    func place(on host: CALayer, size: CGFloat, visible: Bool) {
        guard visible, size > 36, !colors.isEmpty else {
            halo.removeFromSuperlayer()
            halo.removeAllAnimations()
            return
        }
        let outer = size + 8
        if halo.superlayer !== host { host.addSublayer(halo) }
        if halo.bounds.width != outer {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            halo.bounds = CGRect(x:0,y:0,width:outer,height:outer)
            halo.position = .zero
            let mask = CAShapeLayer()
            mask.path = UIBezierPath(ovalIn: halo.bounds.insetBy(dx:1.5,dy:1.5)).cgPath
            mask.strokeColor = UIColor.white.cgColor
            mask.fillColor = nil
            mask.lineWidth = 3
            halo.mask = mask
            CATransaction.commit()
        }
        if UIAccessibility.isReduceMotionEnabled {
            halo.removeAllAnimations()
        } else if halo.animation(forKey:"spin") == nil {
            let spin = CABasicAnimation(keyPath:"transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = 2 * Double.pi
            spin.duration = 7
            spin.repeatCount = .infinity
            halo.add(spin, forKey:"spin")
        }
    }

    let chaos = EyeGramChaosView(frame:.zero)
    let orbit = EyeGramOrbit(frame:.zero)
    let regular = EyeGramMark(frame: .zero)
    let expanded = EyeGramMark(frame: .zero)
    private var key = ""
    private var revision = 0
    private var invalidate: (() -> Void)?
    var width: CGFloat { regular.isHidden ? 0 : (orbit.jewel.image == nil ? 26 : 50) }

    override init() {
        super.init()
        for name in [UIApplication.didBecomeActiveNotification, Notification.Name("EyeGram.BadgeChanged"), UIAccessibility.reduceMotionStatusDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(reload), name: name, object: nil)
        }
    }

    @objc private func reload() {
        revision += 1
        key = ""
        orbit.clear()
        theme("plain")
        regular.show(nil)
        expanded.show(nil)
        invalidate?()
    }

    func bind(_ account: String, _ peer: String, invalidate: @escaping () -> Void) {
        self.invalidate = invalidate
        chaos.bind(account:account,peer:peer)
        let next = account + ":" + peer
        guard key != next else { return }
        key = next
        revision += 1
        orbit.clear()
        theme("plain")
        regular.show(nil)
        expanded.show(nil)
        guard !peer.isEmpty else { return }
        let request = revision
        orbit.configure(account:account,mine:account == peer,gift:nil)
        let finish: (String?, String, [String:Any]?) -> Void = { [weak self] value, style, gift in
            guard let self = self, self.revision == request, let role = value, ["admin","member","moderator","developer","early","support"].contains(role) else { return }
            self.orbit.configure(account:account,mine:account == peer,gift:gift)
            self.theme(style)
            self.regular.show(value)
            self.expanded.show(value)
            self.invalidate?()
        }
        DispatchQueue.main.async { [weak self] in
            guard self?.revision == request else { return }
            EyeGramAccess.shared.readBadge(account: account, peer: peer, finish: finish)
        }
    }
}
