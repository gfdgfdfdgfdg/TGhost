import SwiftUI
import UIKit

// MARK: - Палитра

enum Palette {
    static let obsidian = Color(hex: "08070D")
    static let graphite = Color(hex: "100B1A")
    static let titanium = Color(hex: "282034")
    static let emerald = Color(hex: "C4B5FD")
    static let darkEmerald = Color(hex: "8B5CF6")
    static let softWhite = Color(hex: "F7F5FF")
    static let silver = Color(hex: "91899F")
    static let danger = Color(hex: "FF6B7A")
    static let amber = Color(hex: "FFC46B")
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

    static func avatarColor(for seed: Int64) -> Color {
        let hue = Double((seed.magnitude % 360 * 37) % 360) / 360
        return Color(hue: hue, saturation: 0.52, brightness: 0.66)
    }
}

// MARK: - Градиенты

extension LinearGradient {
    static let emerald = LinearGradient(
        colors: [Color(hex: "C4B5FD"), Color(hex: "A855F7")],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let emeraldDeep = LinearGradient(
        colors: [Color(hex: "C4B5FD"), Color(hex: "8B5CF6")],
        startPoint: .top,
        endPoint: .bottom
    )

    static let silver = LinearGradient(
        colors: [Color(hex: "FFFFFF"), Color(hex: "AAB4C0")],
        startPoint: .top,
        endPoint: .bottom
    )

    static let cardStroke = LinearGradient(
        colors: [Color.white.opacity(0.16), Color.white.opacity(0.02)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

// MARK: - Живой фон

struct AppBackground: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
        ZStack {
            Palette.obsidian

            Circle()
                .fill(Palette.emerald.opacity(0.13))
                .frame(width: 520, height: 520)
                .blur(radius: 150)
                .offset(x: -170 + phase * 36, y: -340 + phase * 24)

            Circle()
                .fill(Palette.darkEmerald.opacity(0.32))
                .frame(width: 560, height: 560)
                .blur(radius: 160)
                .offset(x: 190 - phase * 30, y: 330 - phase * 36)

            LinearGradient(
                colors: [.clear, Palette.obsidian.opacity(0.9), Palette.obsidian],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            withAnimation(.easeInOut(duration: 10).repeatForever(autoreverses: true)) {
                phase = 1
            }
        }
    }
}

/// Фон отдельного чата: едва заметный цветной ореол под перепиской.
struct ChatBackground: View {
    let seed: Int64

    var body: some View {
        GeometryReader { geometry in
        ZStack {
            Palette.obsidian
            Circle()
                .fill(Color.avatarColor(for: seed).opacity(0.16))
                .frame(width: 480, height: 480)
                .blur(radius: 160)
                .offset(x: 140, y: -260)
            Circle()
                .fill(Palette.emerald.opacity(0.06))
                .frame(width: 560, height: 560)
                .blur(radius: 180)
                .offset(x: -180, y: 320)
        }
        .frame(width: geometry.size.width, height: geometry.size.height)
        .clipped()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Стекло

struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = 22
    var stroke: Color = .white.opacity(0.10)
    var fill: Color = .white.opacity(0.045)

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(fill)
                    )
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [stroke, .white.opacity(0.02)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )
            )
    }
}

extension View {
    func glass(cornerRadius: CGFloat = 22) -> some View {
        modifier(GlassBackground(cornerRadius: cornerRadius))
    }
}

struct GlassCard<Content: View>: View {
    var padding: CGFloat
    var cornerRadius: CGFloat
    let content: Content

    init(padding: CGFloat = 18, cornerRadius: CGFloat = 24, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(cornerRadius: cornerRadius)
    }
}

// MARK: - Кнопки

struct PressableStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct FilledButton: View {
    let title: String
    var icon: SVGIcon?
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                Spacer(minLength: 8)
                if let icon {
                    AppIcon(icon: icon, size: 17, color: Palette.obsidian, lineWidth: 2)
                }
            }
            .foregroundStyle(Palette.obsidian)
            .padding(.horizontal, 20)
            .frame(height: 54)
            .background(
                Capsule().fill(LinearGradient.emerald)
            )
            .shadow(color: Palette.emerald.opacity(enabled ? 0.28 : 0), radius: 18, y: 10)
            .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
    }
}

// MARK: - Бейдж Ghost

struct GhostBadge: View {
    var active: Bool
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(active ? Palette.emerald : Palette.silver)
                .frame(width: 6, height: 6)
                .shadow(color: active ? Palette.emerald.opacity(0.9) : .clear, radius: 4)
            Text(compact ? "" : (active ? "GHOST" : "OFF"))
                .font(.system(size: 9, weight: .heavy))
                .tracking(1.6)
                .foregroundStyle(active ? Palette.emerald : Palette.silver)
        }
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.1), lineWidth: 0.7))
        .animation(.easeInOut(duration: 0.25), value: active)
    }
}

// MARK: - Логотип-призрак

struct GhostMark: View {
    var size: CGFloat = 96
    var active: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var float = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            (active ? Palette.emerald : Palette.silver).opacity(0.32),
                            .clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: size * 0.62
                    )
                )
                .frame(width: size * 1.28, height: size * 1.28)
                .blur(radius: size * 0.06)

            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.11), Color.white.opacity(0.03)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size, height: size)
                .overlay(
                    Circle().strokeBorder(
                        LinearGradient.cardStroke,
                        lineWidth: 1
                    )
                )
                .shadow(color: (active ? Palette.emerald : .black).opacity(0.25), radius: size * 0.28, y: size * 0.12)

            AppIcon(
                icon: Lucide.ghost,
                size: size * 0.46,
                color: active ? Palette.emerald : Palette.silver,
                lineWidth: 1.7
            )
        }
        .frame(width: size, height: size)
        .offset(y: float ? -4 : 4)
        .onAppear {
            guard !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                float = true
            }
        }
    }
}

// MARK: - Аватар

struct Avatar: View {
    let title: String
    let seed: Int64
    var photoPath: String? = nil
    var size: CGFloat = 48
    var showRing: Bool = false

    private var initials: String {
        let cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "?" }
        let words = cleaned.split(separator: " ").prefix(2)
        let letters = words.compactMap { $0.first }
        return String(letters).uppercased()
    }

    var body: some View {
        ZStack {
            if let photoPath, let image = ImageCache.shared.image(path: photoPath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                LinearGradient(
                    colors: [
                        Color.avatarColor(for: seed).opacity(0.96),
                        Color.avatarColor(for: seed &* 7 &+ 31).opacity(0.62)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Text(initials)
                    .font(.system(size: size * 0.35, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.94))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.32), .white.opacity(0.03)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: showRing ? 1.5 : 0.8
            )
        )
        .shadow(color: Color.avatarColor(for: seed).opacity(0.26), radius: size * 0.2, y: size * 0.09)
    }
}

// MARK: - Кэш локальных картинок

final class ImageCache {
    static let shared = ImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 120
    }

    func image(path: String) -> UIImage? {
        let key = path as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = UIImage(contentsOfFile: path) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

struct LocalImage: View {
    let path: String
    var contentMode: ContentMode = .fill

    var body: some View {
        if let image = ImageCache.shared.image(path: path) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: contentMode)
        } else {
            Rectangle().fill(Palette.graphite)
        }
    }
}

// MARK: - Скелетон / шиммер

struct Shimmer: ViewModifier {
    @State private var move = false

    func body(content: Content) -> some View {
        content.overlay(
            LinearGradient(
                colors: [.clear, .white.opacity(0.16), .clear],
                startPoint: .leading,
                endPoint: .trailing
            )
            .scaleEffect(x: 0.4, y: 1)
            .offset(x: move ? 240 : -240)
            .blendMode(.plusLighter)
        )
        .clipped()
        .onAppear {
            withAnimation(.linear(duration: 1.9).repeatForever(autoreverses: false)) {
                move = true
            }
        }
    }
}

extension View {
    func shimmering() -> some View { modifier(Shimmer()) }
}

// MARK: - Типографика / секции

struct SectionLabel: View {
    let text: String
    var icon: SVGIcon?

    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                AppIcon(icon: icon, size: 13, color: Palette.silver, lineWidth: 1.8)
            }
            Text(text.uppercased())
                .font(.system(size: 10, weight: .bold))
                .tracking(1.8)
                .foregroundStyle(Palette.silver)
        }
        .padding(.leading, 4)
    }
}

struct DividerLine: View {
    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.06))
            .frame(height: 0.7)
    }
}

// MARK: - Тост

struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            AppIcon(icon: Lucide.sparkles, size: 14, color: Palette.emerald, lineWidth: 1.8)
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.softWhite)
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Capsule().fill(Palette.titanium.opacity(0.94)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
    }
}

// MARK: - Пустое состояние

struct EmptyState: View {
    let icon: SVGIcon
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            AppIcon(icon: icon, size: 30, color: Palette.silver.opacity(0.8), lineWidth: 1.5)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Color.white.opacity(0.04)))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.08), lineWidth: 0.8))
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.softWhite)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(Palette.silver)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
        }
    }
}

// MARK: - Тактильность

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func soft() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

