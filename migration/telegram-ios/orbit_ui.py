"""Presentation-only adapters for the pinned Ghostgram UI sources.

Keep the upstream checkout disposable. Validate every anchor before changing
any UI file so an upstream move cannot silently drop a control.
"""
from pathlib import Path

EDITS = {
    "EyeGramAdminController.swift": [
        ["                    Text(\"Чтобы закрепить подарок, откройте «Мой профиль» и нажмите на значок рядом с аватаром.\").font(.footnote)","                    HStack(alignment:.top,spacing:12) {\n                        Image(systemName:\"gift\").foregroundColor(Color(EGOrbit.accent))\n                        Text(\"Чтобы закрепить подарок, нажмите на значок у аватара в разделе «Мой профиль».\").font(.subheadline)\n                    }.padding(.vertical,4)",1],
        ["lineWidth: 4).frame(width: 28, height: 28).padding(6)","lineWidth: 2.5).frame(width: 22, height: 22).padding(6)",1],
        [".navigationBarItems(trailing: Button(\"Готово\") { presentation.wrappedValue.dismiss() })",".navigationBarItems(trailing: Button(action:{ presentation.wrappedValue.dismiss() }) {\n                Image(systemName:\"checkmark\").font(.headline).frame(minWidth:36,minHeight:36)\n            }.accessibility(label: Text(\"Готово\")))",1],
        ["Text(premium ? \"Для цветной темы отключите «Скрыть бейдж и оформление».\" : \"Доступ к темам выдаёт администратор EyeGram.\").font(.footnote)","if hidden || !premium {\n                        Text(premium ? \"Для выбора темы включите видимость оформления.\" : \"Доступ к темам выдаёт администратор EyeGram.\").font(.footnote).foregroundColor(Color(EGOrbit.muted))\n                    }",1],
        ["        overrideUserInterfaceStyle = .dark\n        view.tintColor = .systemPurple\n        navigationController?.navigationBar.tintColor = .systemPurple\n        view.backgroundColor = .black","        EGOrbit.styleTable(self)\n        search.searchBar.searchTextField.font = .preferredFont(forTextStyle:.body)",1],
        ["        if chaosOwner && user[","        EGOrbit.styleTable(self)\n        if chaosOwner && user[",1],
        ["        tableView.tableHeaderView = overview","        EGOrbit.button(overview)\n        tableView.tableHeaderView = overview",1],
        ["        cell.backgroundColor = UIColor(white: 0.09, alpha: 1)","        EGOrbit.cell(cell)",1],
        ["        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)","        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)\n        EGOrbit.cell(cell)",1],
        ["            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)","            let cell = UITableViewCell(style: .value1, reuseIdentifier: nil)\n            EGOrbit.cell(cell)",2],
        ["toggle.onTintColor = .systemPurple","toggle.onTintColor = EGOrbit.primary\n        toggle.accessibilityLabel = feature.1",1],
        ["        root.view.backgroundColor = .black\n        status.textColor = .white","        root.view.backgroundColor = .systemBackground\n        status.textColor = .label\n        status.adjustsFontForContentSizeCategory = true",1],
        ["        button.tintColor = .systemPurple","        button.tintColor = EGOrbit.accent",1],
        ["        root.view.addSubview(stack)","        root.view.addSubview(stack)\n        EGOrbit.splash(root,stack:stack,button:button)",1],
        ["    @State private var style = \"plain\"","    @State private var appearance = EGOrbit.mode\n    @State private var style = \"plain\"",1],
        ["                Section(header: Text(\"Мой профиль Telegram\")) {","                Section {\n                    EGOrbitIdentity(appearance:Binding(get:{ self.appearance },set:{ value in\n                        self.appearance = value\n                        UserDefaults.standard.set(value,forKey:EGOrbit.preference)\n                    }),premium:premium,identity:identity,minutes:minutes)\n                    .listRowInsets(EdgeInsets(top:0,leading:0,bottom:0,trailing:0))\n                    .listRowBackground(Color.clear)\n                }\n                Section(header: Text(\"Мой профиль Telegram\")) {",1],
        ["                    Text(premium ? \"EyeGram Premium активен\" : \"Стандартный доступ\")\n                    Text(identity).font(.footnote)\n                    Text(\"Сегодня в EyeGram • \" + String(minutes) + \" мин\").font(.footnote)\n","",1],
        ["}.listStyle(GroupedListStyle()).navigationBarTitle(\"Оформление EyeGram\"","}.orbitList().navigationBarTitle(\"Оформление EyeGram\"",1],
        ["        }.navigationViewStyle(StackNavigationViewStyle())","        }.navigationViewStyle(StackNavigationViewStyle())\n        .preferredColorScheme(appearance == 1 ? .light : (appearance == 2 ? .dark : nil))",1],
    ],
    "Items/GGHeaderItem.swift": [
        ["    private let markNode: ASImageNode","    private var orbitHalo: EGMenuHalo?\n    private let markNode: ASImageNode",1],
        ["let markSize = CGSize(width: ggSettingsHeaderMarkSide, height: ggSettingsHeaderMarkSide)","let markSize = CGSize(width: 158, height: 100)",1],
        ["                    strongSelf.markNode.image = ggSettingsHeaderMark(theme: item.theme)","                    strongSelf.markNode.isHidden = true",1],
        ["                strongSelf.titleNode.frame =","                if strongSelf.orbitHalo == nil {\n                    let halo = EGMenuHalo(frame:strongSelf.markNode.frame)\n                    strongSelf.view.addSubview(halo)\n                    strongSelf.orbitHalo = halo\n                    EGOrbit.enter(halo)\n                }\n                strongSelf.orbitHalo?.bounds.size = markSize\n                strongSelf.orbitHalo?.center = CGPoint(x:params.width/2,y:topInset+markSize.height/2)\n                strongSelf.titleNode.frame =",1],
        ["baseFontSize * 20.0","baseFontSize * 23.0",1],
        ["        self.layer.animateAlpha","        guard !EGOrbit.reduce else { return }\n        self.layer.animateAlpha",2],
    ],
    "Style/GGMenuIcons.swift": [
        ["0xE3E3E8","0x8CB5FF",1],
        ["0xB6B6BD","0x245AD6",1],
        ["0x5B5B66","0x3169DF",1],
        ["0x1F1F24","0x1944A2",1],
        ["    if let image = UIImage(bundleImageName: ggSettingsTileName) {","    if let image = UIImage(systemName:\"eye.fill\")?.withTintColor(.white, renderingMode:.alwaysOriginal) {",1],
        ["        return renderAttachAppIcon(iconImage: image)","        let tile = UIGraphicsImageRenderer(size:CGSize(width:60,height:60)).image { output in\n            let ctx = output.cgContext\n            if let ramp = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(), colors:ggBrandColors.map(\\.cgColor) as CFArray, locations:nil) {\n                ctx.drawLinearGradient(ramp,start:.zero,end:CGPoint(x:38,y:60),options:[.drawsAfterEndLocation])\n            }\n            image.draw(in:CGRect(x:9,y:16,width:42,height:28))\n        }\n        return renderAttachAppIcon(iconImage:tile)",1],
        ["private let ggSettingsTileName = \"GGSettingsUI/SettingsTile\"","",1],
    ],
    "Items/GGChoiceCardsItem.swift": [
        ["self.layer.cornerRadius = 10.0","self.layer.cornerRadius = 16.0\n        self.layer.cornerCurve = .continuous\n        self.isAccessibilityElement = true",1],
        ["cornerRadius: 9.0","cornerRadius: 15.0",1],
        ["        self.titleLabel.text = card.title","        self.titleLabel.text = card.title\n        self.accessibilityLabel = card.title\n        self.accessibilityTraits = isSelected ? [.button,.selected] : .button",1],
        ["        if animated {","        if animated && !EGOrbit.reduce {",1],
        ["            self.tapped?()","            if !EGOrbit.reduce {\n                let pulse = CAKeyframeAnimation(keyPath:\"transform.scale\")\n                pulse.values = [1,0.96,1.015,1]\n                pulse.duration = EGOrbit.duration\n                layer.add(pulse,forKey:\"orbit.press\")\n            }\n            self.tapped?()",1],
        ["    @objc private func tapGesture","    override func accessibilityActivate() -> Bool { guard isUserInteractionEnabled else { return false }; tapped?(); return true }\n\n    @objc private func tapGesture",1],
    ],
    "Items/GGSliderItem.swift": [
        ["sliderView.trackColor = item.theme.list.itemAccentColor","sliderView.trackColor = ggMenuIconColor(theme:item.theme)",1],
    ],
    "EyeGramChaos.swift": [
        ["                Button(\"Применить\") { publish() }.disabled(!allowed || version<0)","                EGOrbitAction(busy:busy,action:{ self.publish() }).disabled(!allowed || version<0)",1],
        ["                if !message.isEmpty { Text(message).font(.footnote) }","                if !message.isEmpty {\n                    HStack(alignment:.top,spacing:9) {\n                        Image(systemName:message.hasPrefix(\"Оформление \") || message.hasPrefix(\"Загружена\") ? \"checkmark.circle.fill\" : \"exclamationmark.triangle.fill\")\n                            .foregroundColor(message.hasPrefix(\"Оформление \") || message.hasPrefix(\"Загружена\") ? .green : .orange)\n                        Text(message).font(.footnote)\n                    }.accessibilityElement(children:.combine)\n                }",1],
        ["        }.disabled(busy).navigationBarTitle(\"CHAOS ENGINE\"","        }.orbitList().disabled(busy).navigationBarTitle(\"CHAOS ENGINE\"",1],
        ["Button(\"↑\") {","Button(\"Выше\") {",1],
        ["                    if self.draft.lines.indices.contains(i) { self.draft.lines[i] = value }\n                }))","                    if self.draft.lines.indices.contains(i) { self.draft.lines[i] = value }\n                })).textFieldStyle(RoundedBorderTextFieldStyle())",1],
        ["        button.backgroundColor = .secondarySystemBackground","        EGOrbit.button(button)",1],
        ["        tableView.allowsSelection = false","        EGOrbit.styleTable(self)\n        tableView.allowsSelection = false",1],
        ["        let record = records[indexPath.row]","        EGOrbit.cell(cell)\n        let record = records[indexPath.row]",1],
    ],
    "EyeGramGifts.swift": [
        ["        view.backgroundColor = UIColor(white:0.05,alpha:1)","        overrideUserInterfaceStyle = EGOrbit.style\n        view.backgroundColor = .systemBackground\n        web.scrollView.backgroundColor = .clear\n        web.backgroundColor = .clear\n        view.tintColor = EGOrbit.accent",1],
        ["\"<p style='color:white'>Отсутствуют ресурсы EyeGram</p>\"","\"<meta name=viewport content=width=device-width><style>:root{color-scheme:light dark}body{font:17px -apple-system;padding:32px}</style><p>Отсутствуют ресурсы EyeGram</p>\"",1],
        ["        nameTag.backgroundColor = UIColor.black.withAlphaComponent(0.58)","        nameTag.backgroundColor = UIColor(white:0.065,alpha:0.78)\n        nameTag.layer.cornerCurve = .continuous",1],
        ["!UIAccessibility.isReduceMotionEnabled","!EGOrbit.reduce",2],
    ],
}


def styled(name, source):
    for anchor, replacement, expected in EDITS.get(name, []):
        count = source.count(anchor)
        if count != expected:
            raise ValueError(f"{name}: expected {expected} UI anchors, got {count}: {anchor[:70]}")
        source = source.replace(anchor, replacement)
    return source


def native_source(folder):
    files = ("EyeGramAdminController.swift", "EyeGramGifts.swift",
             "EyeGramChaos.swift", "EyeGramOrbitUI.swift")
    return "\n".join(styled(name, (folder / name).read_text(encoding="utf-8")) for name in files)


def install(folder, target):
    base = target.parent.parent
    updated = {target: native_source(folder)}
    for name in EDITS:
        if "/" in name:
            path = base / name
            updated[path] = styled(name, path.read_text(encoding="utf-8"))
    for path, data in updated.items():
        path.write_text(data, encoding="utf-8")


if __name__ == "__main__":
    # Standalone render for linting, no build, network or installation.
    print(native_source(Path(__file__).resolve().parent))
