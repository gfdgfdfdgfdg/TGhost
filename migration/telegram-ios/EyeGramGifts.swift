import UIKit
import WebKit

private struct Collectible: Decodable {
    static let names = ["Cuban Cigar","Black Lighter","Golden Skull","Mafia Ring","Black Rose","Ace of Spades","Phantom Mask","Silver Chain","Vinyl Record","Vintage Microphone","Evil Vision","Cyber Eye","Blood Eye","Eternal Eye","Glitch Eye","Dead Eye","Golden Vision","Dragon Eye","Cat Eye","Winged Eye","Zero Day","Root Access","Ghost Terminal","Dark Web","Encrypted Drive","Glitch Skull","Anonymous","Black Circuit","Cyber drone","Signal satellite","Royal Watch","Obsidian Crown","Diamond Ring","Golden Vault","Black Card","Royal Signet","Midnight Perfume","Leather bag","Jeweled chalice","Royal fountain pen","Forbidden Book","Cursed Coin","Phantom Hourglass","Dark Relic","Soul Mirror","Raven","Blood Moon","Oracle candle","Bone serpent","Alchemist"]
    let id: Int
    let serial: Int
    let model: Int
    var name: String { Self.names[id - 1] }
    var image: UIImage? {
        guard (0...1).contains(model),
              let path = Bundle.main.path(forResource: String(id - 1 + model * 50), ofType: "png", inDirectory: "Vault") else { return nil }
        return UIImage(contentsOfFile: path)
    }
}

private final class VaultBridge: NSObject, WKScriptMessageHandler {
    weak var host: EyeGramVault?
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let data = message.body as? [String:Any],
              let request = data["body"] as? [String:Any], let seq = data["seq"] as? Int else { return }
        host?.performRequest(request, seq:seq)
    }
}

private final class EyeGramVault: UIViewController, WKNavigationDelegate {
    private let account: String
    private let serial: Int
    private var web: WKWebView!
    init(account: String, serial: Int) {
        self.account = account
        self.serial = serial
        super.init(nibName:nil,bundle:nil)
        modalPresentationStyle = .pageSheet
    }
    required init?(coder:NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        let config = WKWebViewConfiguration()
        let bridge = VaultBridge()
        bridge.host = self
        config.userContentController.add(bridge,name:"vault")
        config.websiteDataStore = .nonPersistent()
        web = WKWebView(frame:view.bounds,configuration:config)
        web.navigationDelegate = self
        web.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        web.isOpaque = false
        web.scrollView.contentInsetAdjustmentBehavior = .never
        view.backgroundColor = UIColor(white:0.05,alpha:1)
        view.addSubview(web)
        NotificationCenter.default.addObserver(self,selector:#selector(checkAccount),name:Notification.Name("EyeGram.BadgeChanged"),object:nil)
        guard let url = Bundle.main.url(forResource:"index",withExtension:"html",subdirectory:"Vault") else {
            web.loadHTMLString("<p style='color:white'>Отсутствуют ресурсы EyeGram</p>",baseURL:nil)
            return
        }
        web.loadFileURL(url,allowingReadAccessTo:url.deletingLastPathComponent())
    }
    @objc private func checkAccount() {
        guard !EyeGramAccess.shared.isCurrent(account) else { return }
        web.isHidden = true
        web.stopLoading()
        web.configuration.userContentController.removeScriptMessageHandler(forName:"vault")
        web.evaluateJavaScript("document.body.replaceChildren()",completionHandler:nil)
        dismiss(animated:false)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = navigationAction.request.url
        decisionHandler(url?.isFileURL == true && url?.lastPathComponent == "index.html" ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        webView.evaluateJavaScript("start(\(serial))", completionHandler:nil)
    }
    func performRequest(_ body:[String:Any], seq:Int) {
        guard let action = body["action"] as? String else { return }
        if action == "close" { dismiss(animated:true); return }
        guard EyeGramAccess.shared.isCurrent(account) else { dismiss(animated:true); return }
        if action == "share", let text = body["text"] as? String {
            let sheet = UIActivityViewController(activityItems:[String(text.prefix(360))],applicationActivities:nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.popoverPresentationController?.sourceRect = CGRect(x:view.bounds.midX,y:view.bounds.midY,width:1,height:1)
            present(sheet,animated:true)
            return
        }
        EyeGramAccess.shared.giftCall(account,body:body) { [weak self] value in
            guard let owner = self, EyeGramAccess.shared.isCurrent(owner.account), !owner.web.isHidden else { return }
            let result = value ?? ["error":"network_error"]
            if result["error"] == nil && ["pairWallet","disconnectWallet","wear","badge","transfer","remove","look","acceptSwap","daily","joinClan","leaveClan","createClan"].contains(action) {
                NotificationCenter.default.post(name:Notification.Name("EyeGram.BadgeChanged"),object:nil)
            }
            guard let data = try? JSONSerialization.data(withJSONObject:result) else { return }
            self?.web.evaluateJavaScript("reply(\(seq),'\(data.base64EncodedString())')",completionHandler:nil)
        }
    }
}

private func decodeGift<T: Decodable>(_ type:T.Type, _ json:Any?) -> T? {
    guard let json = json, let data = try? JSONSerialization.data(withJSONObject:json) else { return nil }
    return try? JSONDecoder().decode(type,from:data)
}

extension EyeGramAccess {
    fileprivate func giftCall(_ account:String, body:[String:Any], done:@escaping ([String:Any]?)->Void) {
        installationCall(account,path:"api/v2/gifts",body:body,done:done)
    }
    fileprivate func installationCall(_ account:String,path:String,body:[String:Any],done:@escaping ([String:Any]?)->Void) {
        guard isCurrent(account), !locked, let token = EyeGramInstallation.read("EyeGram.Installation."+account,create:false)?.token else { done(nil);return }
        let current = generation
        EyeGramAdminAPI.access.request(path,method:"POST",body:body,bearer:token) { [weak self] result in
            guard self?.generation == current else { done(nil);return }
            switch result {
            case let .success(value): done(value)
            case let .failure(error): done(["error":error.localizedDescription])
            }
        }
    }
}

// Two satellite positions leave the native avatar and its gestures untouched.
public final class EyeGramOrbit: UIControl {
    private let live = UIImageView(frame:.zero)
    private let border = CAGradientLayer()
    private let badgeLine = UILabel()
    private var frameLevel = 0
    private let signature = UILabel()
    private var artist = 0
    private let nameTag = UILabel()
    private let stars = CAEmitterLayer()
    private var item: Collectible?
    private var account = ""
    private var mine = false
    public let jewel = UIImageView()
    public let satellite = UIImageView()
    private let accents = (0..<6).map { _ in UIImageView() }
    private func constellation(_ picture: UIImage, motion: Bool) {
        for (i,dot) in accents.enumerated() {
            dot.image = picture
            dot.alpha = i%2 == 0 ? 0.32 : 0.16
            dot.transform = CGAffineTransform(rotationAngle:CGFloat(i)*0.7)
            if motion {
                let shimmer = CABasicAnimation(keyPath:"opacity")
                shimmer.fromValue = 0.12
                shimmer.toValue = 0.46
                shimmer.duration = 1.1 + Double(i)*0.19
                shimmer.autoreverses = true
                shimmer.repeatCount = .infinity
                dot.layer.add(shimmer,forKey:"twinkle")
            }
        }
    }
    public override init(frame: CGRect) {
        super.init(frame:frame)
        live.isUserInteractionEnabled = false
        live.backgroundColor = .clear
        live.contentMode = .scaleAspectFit
        addSubview(live)
        layer.addSublayer(stars)
        nameTag.textAlignment = .center
        nameTag.textColor = .white
        nameTag.font = .boldSystemFont(ofSize:10)
        nameTag.backgroundColor = UIColor.black.withAlphaComponent(0.58)
        nameTag.layer.cornerRadius = 9
        nameTag.clipsToBounds = true
        addSubview(nameTag)
        addTarget(self,action:#selector(openCollection),for:.touchUpInside)
        isAccessibilityElement = true
        accessibilityTraits = .button
        satellite.alpha = 0.8
        clear()
    }
    required init?(coder:NSCoder) { fatalError() }
    public func clear() {
        border.removeFromSuperlayer()
        border.removeAllAnimations()
        badgeLine.removeFromSuperview()
        frameLevel = 0
        signature.removeFromSuperview()
        signature.layer.removeAllAnimations()
        artist = 0
        item = nil
        live.image = nil
        stars.emitterCells = nil
        for dot in accents {
            dot.image = nil
            dot.layer.removeAllAnimations()
        }
        satellite.image = nil
        jewel.image = nil
        satellite.layer.removeAllAnimations()
        isHidden = true
        mine = false
    }
    public func configure(account:String, mine:Bool, gift:[String:Any]?) {
        clear()
        self.account = account
        self.mine = mine
        if let look = gift?["look"] as? [String:Any], let uid = look["uid"] as? Int {
            artist = uid
            let tag = (look["tag"] as? String).map { "["+$0+"] " } ?? ""
            let song = (look["track"] as? Int ?? 0)>0 ? " ♫" : ""
            signature.text = tag + (look["title"] as? String ?? "") + song
            signature.textColor = .white
            signature.font = .boldSystemFont(ofSize:11)
            signature.textAlignment = .center
            signature.adjustsFontSizeToFitWidth = true
            signature.minimumScaleFactor = 0.65
            signature.backgroundColor = UIColor(hue:CGFloat(look["theme"] as? Int ?? 0)/16,saturation:0.65,brightness:0.48,alpha:0.9)
            signature.layer.cornerRadius = 9
            signature.clipsToBounds = true
            addSubview(signature)
            frameLevel = look["level"] as? Int ?? 1
            badgeLine.text = (look["badge"] as? String ?? "") + " · " + String(frameLevel)
            badgeLine.font = .boldSystemFont(ofSize:10)
            badgeLine.textColor = .white
            badgeLine.textAlignment = .center
            badgeLine.adjustsFontSizeToFitWidth = true
            badgeLine.minimumScaleFactor = 0.6
            badgeLine.backgroundColor = UIColor.black.withAlphaComponent(0.65)
            badgeLine.layer.cornerRadius = 7
            badgeLine.clipsToBounds = true
            addSubview(badgeLine)
            let base = signature.backgroundColor ?? .systemBlue
            border.type = .conic
            border.startPoint = CGPoint(x:0.5,y:0.5)
            border.endPoint = CGPoint(x:1,y:0.5)
            border.colors = [base.cgColor,UIColor.white.cgColor,base.cgColor,
                             (frameLevel>=10 ? UIColor.systemYellow : UIColor.systemTeal).cgColor,base.cgColor]
            if !UIAccessibility.isReduceMotionEnabled {
                let glow = CABasicAnimation(keyPath:"opacity")
                glow.fromValue = 0.7
                glow.toValue = 1.0
                glow.duration = 1.8
                glow.autoreverses = true
                glow.repeatCount = .infinity
                signature.layer.add(glow,forKey:"pulse")
                let spin = CABasicAnimation(keyPath:"transform.rotation.z")
                spin.toValue = Double.pi*2
                spin.duration = 10
                spin.repeatCount = .infinity
                border.add(spin,forKey:"rotation")
            }
        }
        item = decodeGift(Collectible.self,gift)
        guard let g = item, (1...50).contains(g.id) else {
            item = nil
            live.isHidden = true
            nameTag.text = mine ? "✦ Подарки" : "Профиль"
            accessibilityLabel = "Оформить профиль EyeGram"
            isHidden = !mine && artist == 0
            return
        }
        let motion = !UIAccessibility.isReduceMotionEnabled
        live.isHidden = false
        guard let image = g.image else { isHidden = true; return }
        live.image = image
        nameTag.text = "#" + String(g.serial)
        accessibilityLabel = g.name + " #" + String(g.serial)
        constellation(image,motion:motion)
        satellite.image = image
        jewel.image = image
        if motion {
            let drift = CABasicAnimation(keyPath:"transform.translation.y")
            drift.fromValue = -4
            drift.toValue = 5
            drift.duration = 1.65
            drift.autoreverses = true
            drift.repeatCount = .infinity
            satellite.layer.add(drift,forKey:"drift")
            let cell = CAEmitterCell()
            cell.contents = UIGraphicsImageRenderer(size:CGSize(width:24,height:24)).image { _ in
                UIColor.white.setFill()
                let p = UIBezierPath()
                p.move(to:CGPoint(x:12,y:0))
                for point in [CGPoint(x:15,y:9),CGPoint(x:24,y:12),CGPoint(x:15,y:15),CGPoint(x:12,y:24),CGPoint(x:9,y:15),CGPoint(x:0,y:12),CGPoint(x:9,y:9)] { p.addLine(to:point) }
                p.close()
                p.fill()
            }.cgImage
            cell.birthRate = 8
            cell.lifetime = 1.4
            cell.alphaSpeed = -0.75
            cell.scale = 0.21
            cell.velocity = 22
            cell.emissionRange = 2*CGFloat.pi
            stars.emitterCells = [cell]
        }
        isHidden = false
    }
    public func position(in host:UIView, center:CGPoint, radius:CGFloat, visible:Bool) {
        if superview !== host {
            for dot in accents { host.addSubview(dot) }
            host.addSubview(satellite)
            host.addSubview(self)
        }
        let gap = min(center.x,host.bounds.width-center.x)-radius
        isHidden = !visible || gap < 46 || (item == nil && !mine && artist == 0)
        for (i,dot) in accents.enumerated() {
            let sign: CGFloat = i < 3 ? -1 : 1
            let offset = CGFloat(i%3)
            dot.isHidden = isHidden || item == nil || gap < 96
            dot.bounds = CGRect(x:0,y:0,width:16+offset*3,height:16+offset*3)
            dot.center = CGPoint(x:center.x+sign*(radius+17+offset*28),y:center.y+(offset == 1 ? -37 : (offset == 2 ? 18 : 34)))
        }
        satellite.isHidden = isHidden || item == nil || gap < 70
        stars.birthRate = isHidden ? 0 : 1
        let w = min(78,max(46,gap-6))
        frame = CGRect(x:center.x+radius+3,y:center.y-23,width:w,height:70)
        badgeLine.frame = CGRect(x:0,y:70,width:w,height:15)
        if artist>0 && !isHidden {
            if border.superlayer !== host.layer { host.layer.insertSublayer(border,below:layer) }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            border.position = center
            let side = radius*2+10
            if border.bounds.width != side {
                border.bounds = CGRect(x:0,y:0,width:side,height:side)
                let ring = CAShapeLayer()
                ring.path = UIBezierPath(ovalIn:border.bounds.insetBy(dx:2,dy:2)).cgPath
                ring.fillColor = UIColor.clear.cgColor
                ring.strokeColor = UIColor.white.cgColor
                ring.lineWidth = frameLevel>=25 ? 4 : 2
                if frameLevel>=10 { ring.lineDashPattern = [12,3,2,3] }
                border.mask = ring
            }
            CATransaction.commit()
        } else { border.removeFromSuperlayer() }
        signature.frame = CGRect(x:0,y:-9,width:w,height:19)
        live.frame = CGRect(x:(w-56)/2,y:0,width:56,height:56)
        stars.emitterPosition = CGPoint(x:w/2,y:25)
        nameTag.frame = CGRect(x:0,y:item == nil ? 14 : 50,width:w,height:19)
        satellite.frame = CGRect(x:center.x-radius-58,y:center.y-21,width:46,height:46)
    }
    @objc private func openCollection() {
        guard EyeGramAccess.shared.isCurrent(account), mine || item != nil || artist>0 else { return }
        var presenter = window?.rootViewController
        while let modal = presenter?.presentedViewController { presenter = modal }
        presenter?.present(EyeGramVault(account:account,serial:mine ? (item?.serial ?? 0) : (artist>0 ? -artist : (item?.serial ?? 0))),animated:true)
    }
}
