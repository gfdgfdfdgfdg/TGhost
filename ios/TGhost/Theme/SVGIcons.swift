import SwiftUI

// MARK: - Модель SVG

enum SVGElement {
    case path(String)
    case circle(cx: CGFloat, cy: CGFloat, r: CGFloat)
    case ellipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat)
    case line(x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat)
    case rect(x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, radius: CGFloat)
    case polyline(String)
    case polygon(String)
}

struct SVGIcon {
    let elements: [SVGElement]

    var path: Path {
        var path = Path()
        for element in elements {
            switch element {
            case .path(let data):
                var builder = SVGPathBuilder(data: data)
                path.addPath(builder.build())
            case .circle(let cx, let cy, let r):
                path.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
            case .ellipse(let cx, let cy, let rx, let ry):
                path.addEllipse(in: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
            case .line(let x1, let y1, let x2, let y2):
                path.move(to: CGPoint(x: x1, y: y1))
                path.addLine(to: CGPoint(x: x2, y: y2))
            case .rect(let x, let y, let width, let height, let radius):
                let rect = CGRect(x: x, y: y, width: width, height: height)
                if radius > 0 {
                    path.addRoundedRect(in: rect, cornerSize: CGSize(width: radius, height: radius))
                } else {
                    path.addRect(rect)
                }
            case .polyline(let points):
                let values = points.split(separator: ",").compactMap { Double($0).map { CGFloat($0) } }
                guard values.count >= 4 else { continue }
                path.move(to: CGPoint(x: values[0], y: values[1]))
                for index in stride(from: 2, to: values.count - 1, by: 2) {
                    path.addLine(to: CGPoint(x: values[index], y: values[index + 1]))
                }
            case .polygon(let points):
                let values = points.split(separator: ",").compactMap { Double($0).map { CGFloat($0) } }
                guard values.count >= 4 else { continue }
                path.move(to: CGPoint(x: values[0], y: values[1]))
                for index in stride(from: 2, to: values.count - 1, by: 2) {
                    path.addLine(to: CGPoint(x: values[index], y: values[index + 1]))
                }
                path.closeSubpath()
            }
        }
        return path
    }
}

// MARK: - Парсер path d="..."

struct SVGPathBuilder {
    private let characters: [Character]
    private var index = 0
    private var path = Path()
    private var current = CGPoint.zero
    private var subpathStart = CGPoint.zero
    private var lastControl: CGPoint?

    init(data: String) {
        characters = Array(data)
    }

    mutating func build() -> Path {
        var command: Character = "M"

        while true {
            skipSeparators()
            guard index < characters.count else { break }

            let character = characters[index]
            if character.isLetter {
                command = character
                index += 1
                if character == "Z" || character == "z" {
                    path.closeSubpath()
                    current = subpathStart
                    lastControl = nil
                    continue
                }
            }

            guard let first = nextNumber() else { break }

            switch command {
            case "M", "m":
                let point = CGPoint(x: first, y: nextNumber() ?? 0)
                let target = command == "m"
                    ? CGPoint(x: current.x + point.x, y: current.y + point.y)
                    : point
                path.move(to: target)
                current = target
                subpathStart = target
                lastControl = nil
                command = command == "M" ? "L" : "l"

            case "L", "l":
                let point = CGPoint(x: first, y: nextNumber() ?? 0)
                let target = command == "l"
                    ? CGPoint(x: current.x + point.x, y: current.y + point.y)
                    : point
                path.addLine(to: target)
                current = target
                lastControl = nil

            case "H", "h":
                let target = command == "h" ? current.x + first : first
                let point = CGPoint(x: target, y: current.y)
                path.addLine(to: point)
                current = point
                lastControl = nil

            case "V", "v":
                let target = command == "v" ? current.y + first : first
                let point = CGPoint(x: current.x, y: target)
                path.addLine(to: point)
                current = point
                lastControl = nil

            case "C", "c":
                let control1 = point(first, nextNumber() ?? 0, relative: command == "c")
                let control2 = point(nextNumber() ?? 0, nextNumber() ?? 0, relative: command == "c")
                let target = point(nextNumber() ?? 0, nextNumber() ?? 0, relative: command == "c")
                path.addCurve(to: target, control1: control1, control2: control2)
                current = target
                lastControl = control2

            case "S", "s":
                let reflected = lastControl.map { CGPoint(x: current.x * 2 - $0.x, y: current.y * 2 - $0.y) } ?? current
                let control2 = point(first, nextNumber() ?? 0, relative: command == "s")
                let target = point(nextNumber() ?? 0, nextNumber() ?? 0, relative: command == "s")
                path.addCurve(to: target, control1: reflected, control2: control2)
                current = target
                lastControl = control2

            case "Q", "q":
                let control = point(first, nextNumber() ?? 0, relative: command == "q")
                let target = point(nextNumber() ?? 0, nextNumber() ?? 0, relative: command == "q")
                path.addQuadCurve(to: target, control: control)
                current = target
                lastControl = control

            case "T", "t":
                let control = lastControl.map { CGPoint(x: current.x * 2 - $0.x, y: current.y * 2 - $0.y) } ?? current
                let target = point(first, nextNumber() ?? 0, relative: command == "t")
                path.addQuadCurve(to: target, control: control)
                current = target
                lastControl = control

            case "A", "a":
                let rx = first
                let ry = nextNumber() ?? rx
                let rotation = nextNumber() ?? 0
                let largeArc = (nextNumber() ?? 0) != 0
                let sweep = (nextNumber() ?? 0) != 0
                let target = point(nextNumber() ?? 0, nextNumber() ?? 0, relative: command == "a")
                arc(rx: rx, ry: ry, rotation: rotation, largeArc: largeArc, sweep: sweep, to: target)
                lastControl = nil

            default:
                // Неизвестная команда: не зацикливаемся.
                return path
            }
        }

        return path
    }

    // MARK: helpers

    private func point(_ x: CGFloat, _ y: CGFloat, relative: Bool) -> CGPoint {
        relative
            ? CGPoint(x: current.x + x, y: current.y + y)
            : CGPoint(x: x, y: y)
    }

    private mutating func skipSeparators() {
        while index < characters.count {
            let character = characters[index]
            if character == "," || character == " " || character == "\n" || character == "\t" || character == "\r" {
                index += 1
            } else {
                break
            }
        }
    }

    private mutating func nextNumber() -> CGFloat? {
        skipSeparators()
        guard index < characters.count else { return nil }

        var text = ""
        if characters[index] == "-" || characters[index] == "+" {
            text.append(characters[index])
            index += 1
        }

        var seenDot = false
        while index < characters.count {
            let character = characters[index]
            if character.isNumber {
                text.append(character)
                index += 1
            } else if character == "." && !seenDot {
                seenDot = true
                text.append(character)
                index += 1
            } else if character == "e" || character == "E" {
                text.append(character)
                index += 1
                if index < characters.count, characters[index] == "-" || characters[index] == "+" {
                    text.append(characters[index])
                    index += 1
                }
            } else {
                break
            }
        }

        return Double(text).map { CGFloat($0) }
    }

    private mutating func arc(
        rx: CGFloat,
        ry: CGFloat,
        rotation: CGFloat,
        largeArc: Bool,
        sweep: Bool,
        to end: CGPoint
    ) {
        var rx = abs(rx)
        var ry = abs(ry)
        guard rx > 0, ry > 0, end != current else {
            current = end
            return
        }

        let phi = rotation * .pi / 180
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)

        let dx = (current.x - end.x) / 2
        let dy = (current.y - end.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy

        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let scale = sqrt(lambda)
            rx *= scale
            ry *= scale
        }

        let numerator = max(0, rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p)
        let denominator = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        let sign: CGFloat = largeArc != sweep ? 1 : -1
        let factor = denominator == 0 ? 0 : sign * sqrt(numerator / denominator)
        let cxp = factor * rx * y1p / ry
        let cyp = -factor * ry * x1p / rx
        let cx = cosPhi * cxp - sinPhi * cyp + (current.x + end.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (current.y + end.y) / 2

        func vectorAngle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let length = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            guard length > 0 else { return 0 }
            var value = acos(max(-1, min(1, dot / length)))
            if ux * vy - uy * vx < 0 { value = -value }
            return value
        }

        let startAngle = vectorAngle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = vectorAngle(
            (x1p - cxp) / rx,
            (y1p - cyp) / ry,
            (-x1p - cxp) / rx,
            (-y1p - cyp) / ry
        )
        if !sweep && delta > 0 { delta -= 2 * .pi }
        if sweep && delta < 0 { delta += 2 * .pi }

        let segments = max(1, Int(ceil(abs(delta) / (.pi / 2))))
        let step = delta / CGFloat(segments)

        func position(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: cx + rx * cosPhi * cos(angle) - ry * sinPhi * sin(angle),
                y: cy + rx * sinPhi * cos(angle) + ry * cosPhi * sin(angle)
            )
        }

        func derivative(_ angle: CGFloat) -> CGPoint {
            CGPoint(
                x: -rx * cosPhi * sin(angle) - ry * sinPhi * cos(angle),
                y: -rx * sinPhi * sin(angle) + ry * cosPhi * cos(angle)
            )
        }

        for segment in 0..<segments {
            let a1 = startAngle + CGFloat(segment) * step
            let a2 = a1 + step
            let p1 = position(a1)
            let p2 = position(a2)
            let alpha = 4 / 3 * tan(step / 4)
            let d1 = derivative(a1)
            let d2 = derivative(a2)
            let control1 = CGPoint(x: p1.x + alpha * d1.x, y: p1.y + alpha * d1.y)
            let control2 = CGPoint(x: p2.x - alpha * d2.x, y: p2.y - alpha * d2.y)
            path.addCurve(to: p2, control1: control1, control2: control2)
        }
        current = end
    }
}

// MARK: - SwiftUI-рендер

struct SVGIconShape: Shape {
    let icon: SVGIcon

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(
                CGAffineTransform(
                    translationX: rect.minX + (rect.width - 24 * scale) / 2,
                    y: rect.minY + (rect.height - 24 * scale) / 2
                )
            )
        return icon.path.applying(transform)
    }
}

struct AppIcon: View {
    let icon: SVGIcon
    var size: CGFloat = 20
    var color: Color = Palette.softWhite
    var lineWidth: CGFloat = 1.8

    var body: some View {
        SVGIconShape(icon: icon)
            .stroke(
                color,
                style: StrokeStyle(
                    lineWidth: lineWidth * size / 24,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .frame(width: size, height: size)
    }
}

struct IconTile: View {
    let icon: SVGIcon
    var active: Bool = true
    var size: CGFloat = 19

    var body: some View {
        AppIcon(
            icon: icon,
            size: size,
            color: active ? Palette.emerald : Palette.silver,
            lineWidth: 1.7
        )
        .frame(width: 38, height: 38)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? Palette.emerald.opacity(0.10) : Color.white.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    active ? Palette.emerald.opacity(0.22) : Color.white.opacity(0.07),
                    lineWidth: 0.8
                )
        )
    }
}
