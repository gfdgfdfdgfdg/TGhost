import SwiftUI
import UIKit

struct FormattedTextView: View {
    let text: String
    let entities: [FormattedEntity]
    var fontSize: CGFloat = 14
    var color: Color = Palette.softWhite

    @State private var revealSpoilers = false
    @EnvironmentObject private var model: AppModel

    private var hasSpoiler: Bool { entities.contains { $0.type == "textEntityTypeSpoiler" } }
    private var customEmojiIds: [Int64] { entities.filter { $0.type == "textEntityTypeCustomEmoji" && $0.customEmojiId > 0 }.map(\.customEmojiId) }

    var body: some View {
        Group {
            if text.isEmpty {
                EmptyView()
            } else if entities.isEmpty {
                Text(text)
                    .font(.system(size: fontSize))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(attributedText)
                    .font(.system(size: fontSize))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .onTapGesture { if hasSpoiler { revealSpoilers.toggle() } }
        .onAppear { model.requestCustomEmoji(customEmojiIds) }
        .onChange(of: customEmojiIds) { _, ids in model.requestCustomEmoji(ids) }
    }

    private var attributedText: AttributedString {
        let source = text as NSString
        let mutable = NSMutableAttributedString(string: text)
        let fullRange = NSRange(location: 0, length: source.length)
        let baseFont = UIFont.systemFont(ofSize: fontSize)
        mutable.addAttribute(.font, value: baseFont, range: fullRange)

        func validRange(_ entity: FormattedEntity) -> NSRange? {
            guard entity.offset < source.length, entity.length > 0 else { return nil }
            let length = min(entity.length, source.length - entity.offset)
            return NSRange(location: entity.offset, length: length)
        }

        for entity in entities {
            guard let range = validRange(entity) else { continue }
            switch entity.type {
            case "textEntityTypeBold":
                mutable.addAttribute(.font, value: UIFont.boldSystemFont(ofSize: fontSize), range: range)
            case "textEntityTypeItalic":
                let font = UIFont.systemFont(ofSize: fontSize)
                if let descriptor = font.fontDescriptor.withSymbolicTraits(.traitItalic) {
                    mutable.addAttribute(.font, value: UIFont(descriptor: descriptor, size: fontSize), range: range)
                }
            case "textEntityTypeUnderline":
                mutable.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case "textEntityTypeStrikethrough":
                mutable.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case "textEntityTypeCode", "textEntityTypePreCode", "textEntityTypePre":
                mutable.addAttribute(.font, value: UIFont.monospacedSystemFont(ofSize: fontSize - 1, weight: .regular), range: range)
                mutable.addAttribute(.backgroundColor, value: UIColor.gray.withAlphaComponent(0.18), range: range)
            case "textEntityTypeSpoiler":
                if !revealSpoilers {
                    mutable.addAttribute(.foregroundColor, value: UIColor.secondaryLabel, range: range)
                    mutable.addAttribute(.backgroundColor, value: UIColor.secondaryLabel, range: range)
                }
            case "textEntityTypeUrl":
                let selected = source.substring(with: range)
                if let url = URL(string: selected) { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypeTextUrl":
                if let url = URL(string: entity.url) { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypeMention":
                let selected = source.substring(with: range).trimmingCharacters(in: CharacterSet(charactersIn: "@"))
                if let url = URL(string: "https://t.me/" + selected) { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypeMentionName":
                if let url = URL(string: "tg://user?id=\(entity.userId)") { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypeEmail":
                let selected = source.substring(with: range)
                if let url = URL(string: "mailto:" + selected) { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypePhoneNumber":
                let selected = source.substring(with: range)
                if let url = URL(string: "tel:" + selected.filter { $0.isNumber || $0 == "+" }) { mutable.addAttribute(.link, value: url, range: range) }
            case "textEntityTypeCustomEmoji":
                break
            default:
                break
            }
        }
        let customEmojiEntities = entities
            .filter { $0.type == "textEntityTypeCustomEmoji" }
            .sorted { $0.offset > $1.offset }
        for entity in customEmojiEntities {
            guard entity.offset < source.length, entity.length > 0 else { continue }
            let length = min(entity.length, source.length - entity.offset)
            let range = NSRange(location: entity.offset, length: length)
            applyCustomEmoji(entity, range: range, mutable: mutable)
        }
        return AttributedString(mutable)
    }

    private func applyCustomEmoji(_ entity: FormattedEntity, range: NSRange, mutable: NSMutableAttributedString) {
        guard let path = model.customEmojiPaths[entity.customEmojiId], let image = UIImage(contentsOfFile: path) else { return }
        let attachment = NSTextAttachment()
        attachment.image = image
        let side = fontSize + 4
        attachment.bounds = CGRect(x: 0, y: -3, width: side, height: side)
        mutable.replaceCharacters(in: range, with: NSAttributedString(attachment: attachment))
    }
}
