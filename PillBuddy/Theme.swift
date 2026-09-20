import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum Theme {
    static let pink = Color(hex: 0xFF5C8A)
    static let deepPink = Color(hex: 0xD6336C)
    static let hotPink = Color(hex: 0xFF3D7F)
    static let blush = Color(hex: 0xFFD6E2)
    static let softPink = Color(hex: 0xFFEEF3)
    static let cream = Color(hex: 0xFFF8FA)
    static let ink = Color(hex: 0x3B1F2B)
    static let inkSoft = Color(hex: 0x8A6675)
    static let mint = Color(hex: 0x2FBF71)
    static let warning = Color(hex: 0xFF8C42)
    static let danger = Color(hex: 0xE5383B)
    static let sky = Color(hex: 0x6EC1E4)
    static let lavender = Color(hex: 0xB89CFF)

    static var gradient: LinearGradient {
        LinearGradient(colors: [pink, deepPink], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var background: some View {
        LinearGradient(colors: [softPink, cream, cream], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

/// Each medication owns a colour; the whole UI for that drug is tinted with it.
enum MedColor: String, Codable, CaseIterable {
    case pink, coral, blue, red, teal, purple, amber, green, gray

    var main: Color {
        switch self {
        case .pink:   return Color(hex: 0xFF5C8A)
        case .coral:  return Color(hex: 0xFF7A59)
        case .blue:   return Color(hex: 0x4A8DFF)
        case .red:    return Color(hex: 0xE5484D)
        case .teal:   return Color(hex: 0x1FB6A6)
        case .purple: return Color(hex: 0x9B6BFF)
        case .amber:  return Color(hex: 0xF5A623)
        case .green:  return Color(hex: 0x3CB371)
        case .gray:   return Color(hex: 0x8A8A9A)
        }
    }

    var deep: Color {
        switch self {
        case .pink:   return Color(hex: 0xD6336C)
        case .coral:  return Color(hex: 0xD9522F)
        case .blue:   return Color(hex: 0x2A64D6)
        case .red:    return Color(hex: 0xB82C31)
        case .teal:   return Color(hex: 0x11857A)
        case .purple: return Color(hex: 0x6E43D9)
        case .amber:  return Color(hex: 0xC77E0A)
        case .green:  return Color(hex: 0x27874F)
        case .gray:   return Color(hex: 0x5E5E6E)
        }
    }

    var soft: Color {
        switch self {
        case .pink:   return Color(hex: 0xFFD6E2)
        case .coral:  return Color(hex: 0xFFDCD2)
        case .blue:   return Color(hex: 0xD6E4FF)
        case .red:    return Color(hex: 0xFAD4D6)
        case .teal:   return Color(hex: 0xCDF2EE)
        case .purple: return Color(hex: 0xE3D9FF)
        case .amber:  return Color(hex: 0xFCE9C6)
        case .green:  return Color(hex: 0xD3F1DE)
        case .gray:   return Color(hex: 0xE5E5EC)
        }
    }

    var gradient: LinearGradient {
        LinearGradient(colors: [main, deep], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

// MARK: - Reusable styles

struct CardModifier: ViewModifier {
    var padding: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Theme.deepPink.opacity(0.08), radius: 16, y: 6)
            )
    }
}

extension View {
    func card(padding: CGFloat = 20) -> some View {
        modifier(CardModifier(padding: padding))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    /// Pip pink by default; medication pages pass their own colour so the call to action matches the chrome.
    var gradient: LinearGradient = Theme.gradient
    var shadow: Color = Theme.pink
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
            .background(
                Capsule()
                    .fill(gradient)
                    .shadow(color: shadow.opacity(0.45), radius: 14, y: 8)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .semibold))
            .foregroundStyle(Theme.deepPink)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(Theme.blush))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static func primary(_ color: MedColor) -> PrimaryButtonStyle { PrimaryButtonStyle(gradient: color.gradient, shadow: color.main) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

/// Paints the status-bar area so scrolled content never collides with the clock.
struct StatusBarBackdrop: ViewModifier {
    func body(content: Content) -> some View {
        GeometryReader { geo in
            content
                .overlay(alignment: .top) {
                    VStack(spacing: 0) {
                        Theme.softPink
                            .frame(height: geo.safeAreaInsets.top + 2)
                        LinearGradient(colors: [Theme.softPink, Theme.softPink.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: 10)
                    }
                    .offset(y: -geo.safeAreaInsets.top)
                    .allowsHitTesting(false)
                }
        }
    }
}

extension View {
    func statusBarBackdrop() -> some View { modifier(StatusBarBackdrop()) }
}

/// Large in-content page title, used instead of the system navigation bar.
struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
            if let subtitle {
                Text(subtitle)
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

/// A single labelled row with an icon in a tinted circle.
struct IconRow: View {
    let symbol: String
    let tint: Color
    var mascotMood: PillMascot.Mood? = nil
    let title: String
    var detail: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                Circle().fill(tint.opacity(0.14))
                if let mascotMood {
                    PillMascot(mood: mascotMood)
                        .frame(width: 30)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(tint)
                }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.ink)
                if let detail {
                    Text(detail)
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
