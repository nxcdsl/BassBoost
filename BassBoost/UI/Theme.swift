import SwiftUI

enum BBColor {
    static let background = Color(hex: 0x05060A)
    static let backgroundLift = Color(hex: 0x0A0C13)
    static let surface = Color(hex: 0x0E1119)
    static let surfaceHigh = Color(hex: 0x151925)
    static let surfaceSoft = Color(hex: 0x1B2030)
    static let stroke = Color.white.opacity(0.08)
    static let strokeStrong = Color.white.opacity(0.14)
    static let textPrimary = Color(hex: 0xF6F4FF)
    static let textSecondary = Color(hex: 0x9297AB)
    static let textTertiary = Color(hex: 0x5E6478)
    static let violet = Color(hex: 0x8B5CF6)
    static let electric = Color(hex: 0xA875FF)
    static let violetDeep = Color(hex: 0x4C1D95)
    static let orange = Color(hex: 0xFF7A1A)
    static let amber = Color(hex: 0xFFB547)
    static let cyan = Color(hex: 0x38D9E6)
    static let lime = Color(hex: 0xA3E635)
    static let green = Color(hex: 0x5EE6A0)
    static let red = Color(hex: 0xFF5D6C)
    static let pink = Color(hex: 0xF472B6)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    static func accent(named name: String) -> Color {
        switch name {
        case "orange": return BBColor.orange
        case "amber": return BBColor.amber
        case "cyan": return BBColor.cyan
        case "lime": return BBColor.lime
        case "red": return BBColor.red
        case "pink": return BBColor.pink
        case "electric": return BBColor.electric
        default: return BBColor.violet
        }
    }
}

extension LinearGradient {
    static let bbElectric = LinearGradient(
        colors: [Color(hex: 0xB58CFF), Color(hex: 0x7C4DFF), Color(hex: 0x5B34E8)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let bbOrange = LinearGradient(
        colors: [Color(hex: 0xFFB067), Color(hex: 0xFF7A1A), Color(hex: 0xE24E00)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let bbCard = LinearGradient(
        colors: [Color(hex: 0x161A27), Color(hex: 0x0D1018)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let bbKnob = LinearGradient(
        colors: [Color(hex: 0x343A4D), Color(hex: 0x1B1F2C), Color(hex: 0x0B0D14)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension Font {
    static func bbDisplay(_ size: CGFloat = 34) -> Font { .system(size: size, weight: .black, design: .default) }
    static func bbTitle(_ size: CGFloat = 26) -> Font { .system(size: size, weight: .bold, design: .default) }
    static func bbHeading(_ size: CGFloat = 18) -> Font { .system(size: size, weight: .semibold, design: .rounded) }
    static func bbBody(_ size: CGFloat = 15) -> Font { .system(size: size, weight: .regular, design: .rounded) }
    static func bbCaption(_ size: CGFloat = 12) -> Font { .system(size: size, weight: .medium, design: .rounded) }
    static func bbMono(_ size: CGFloat = 14, weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

enum BBFormat {
    static func db(_ value: Double, digits: Int = 1) -> String {
        guard value.isFinite else { return "—" }
        if value <= -119 { return "−∞" }
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "")
        return String(format: "%@%.\(digits)f dB", sign, abs(value))
    }

    static func dbNumber(_ value: Double, digits: Int = 1) -> String {
        guard value.isFinite else { return "—" }
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "")
        return String(format: "%@%.\(digits)f", sign, abs(value))
    }

    static func hz(_ value: Double) -> String {
        String(format: "%.0f Hz", value)
    }

    static func hzDecimal(_ value: Double) -> String {
        String(format: "%.1f Hz", value)
    }

    static func percent(_ value: Double, digits: Int = 0) -> String {
        String(format: "%.\(digits)f%%", value)
    }

    static func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    static func bytes(_ count: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
    }
}

struct PressureButtonStyle: ButtonStyle {
    var tint: Color = BBColor.violet
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.bbHeading(15))
            .foregroundStyle(prominent ? Color.white : BBColor.textPrimary)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity)
            .background {
                if prominent {
                    LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    BBColor.surfaceHigh
                }
            }
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(prominent ? Color.white.opacity(0.18) : BBColor.strokeStrong, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: prominent ? tint.opacity(0.32) : .clear, radius: 16, y: 6)
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct IconButtonStyle: ButtonStyle {
    var active: Bool = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(active ? Color.white : BBColor.textSecondary)
            .frame(width: 42, height: 42)
            .background(active ? BBColor.violet.opacity(0.28) : BBColor.surfaceHigh)
            .overlay(Circle().stroke(active ? BBColor.violet.opacity(0.7) : BBColor.stroke, lineWidth: 1))
            .clipShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}