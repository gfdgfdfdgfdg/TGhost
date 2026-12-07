import SwiftUI

enum Palette {
    static let obsidian = Color(hex: "08090B")
    static let graphite = Color(hex: "111417")
    static let titanium = Color(hex: "24292F")
    static let emerald = Color(hex: "00DFA2")
    static let darkEmerald = Color(hex: "006B50")
    static let softWhite = Color(hex: "F5F7FA")
    static let silver = Color(hex: "8A919B")
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b, a: Double
        switch cleaned.count {
        case 6:
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
            a = 1
        case 8:
            r = Double((value >> 24) & 0xFF) / 255
            g = Double((value >> 16) & 0xFF) / 255
            b = Double((value >> 8) & 0xFF) / 255
            a = Double(value & 0xFF) / 255
        default:
            r = 0; g = 0; b = 0; a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

struct GhostBadge: View {
    var active: Bool

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? Palette.emerald : Palette.silver)
                .frame(width: 6, height: 6)
            Text(active ? "GHOST ON" : "GHOST OFF")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.2)
                .foregroundStyle(active ? Palette.emerald : Palette.silver)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.7))
    }
}

struct PrimaryAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
