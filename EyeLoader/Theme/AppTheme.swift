import SwiftUI
import UIKit

// MARK: - Theme mode

enum ThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    /// nil = follow the system setting
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var next: ThemeMode {
        switch self {
        case .system: return .light
        case .light: return .dark
        case .dark: return .system
        }
    }
}

// MARK: - Theme manager

final class ThemeManager: ObservableObject {
    private static let storageKey = "eyeloader.themeMode"

    @Published var mode: ThemeMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: Self.storageKey) }
    }

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.storageKey) ?? ThemeMode.system.rawValue
        self.mode = ThemeMode(rawValue: raw) ?? .system
    }

    func cycle() {
        mode = mode.next
    }
}

// MARK: - NovaSurf design tokens (ocean blue, cyan and violet surfaces)

enum Theme {
    // Colors ---------------------------------------------------------------------------------------------
    static let background    = dynamic(light: 0xF4F3FA, dark: 0x0E0E12)
    static let surface       = dynamic(light: 0xFFFFFF, dark: 0x1B1B22)
    /// A step above `surface` (floating cards, popovers).
    static let surfaceRaised = dynamic(light: 0xFFFFFF, dark: 0x24242E)
    /// Quiet fill for tracks, inactive chips and segmented controls.
    static let fill          = dynamic(light: 0xECE9F8, dark: 0x2A2A36)
    static let surfaceStroke = dynamic(light: 0xE4E2F0, dark: 0x2C2C38)
    static let textPrimary   = dynamic(light: 0x15141C, dark: 0xF5F5F8)
    static let textSecondary = dynamic(light: 0x6E6B80, dark: 0x9C9AAE)
    static let accent        = dynamic(light: 0x087EDB, dark: 0x55CFFF)
    static let brandBlue    = dynamic(light: 0x246BEB, dark: 0x65A8FF)
    static let brandCyan    = dynamic(light: 0x12AFCB, dark: 0x55DDF2)
    static let brandViolet  = dynamic(light: 0x7046D8, dark: 0xB49AFF)
    static let brandGold    = dynamic(light: 0xB77916, dark: 0xFFD36A)

    // Status colors
    static let success       = dynamic(light: 0x1E9E63, dark: 0x3DD68C)
    static let warning       = dynamic(light: 0xD97706, dark: 0xFFB347)
    static let danger        = dynamic(light: 0xD93B4A, dark: 0xFF6B78)

    /// Soft accent wash for icon wells and highlighted rows.
    static var accentSoft: Color { accent.opacity(0.14) }

    // Start-page hero gradient (used when no custom wallpaper is set)
    static let heroTop       = dynamic(light: 0xCDEFFF, dark: 0x102D57)
    static let heroBottom    = dynamic(light: 0xF4F3FA, dark: 0x0E0E12)

    static let accentGradient = LinearGradient(
        colors: [brandCyan, brandBlue, brandViolet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // Spacing scale (pt) ---------------------------------------------------------------------------------
    enum Space {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    // Corner radii (always .continuous) ---------------------------------------------------------------
    enum Radius {
        static let s: CGFloat = 10
        static let m: CGFloat = 14
        static let l: CGFloat = 20
        static let xl: CGFloat = 28
    }

    // Typography: text styles, so Dynamic Type works everywhere. Rounded design for display text. ----
    enum Typo {
        static let largeTitle = Font.system(.largeTitle, design: .rounded).weight(.bold)
        static let title = Font.system(.title2, design: .rounded).weight(.bold)
        static let headline = Font.system(.headline, design: .rounded)
        static let body = Font.system(.body)
        static let subheadline = Font.system(.subheadline)
        static let subheadlineStrong = Font.system(.subheadline).weight(.semibold)
        static let footnote = Font.system(.footnote)
        static let caption = Font.system(.caption)
        static let captionStrong = Font.system(.caption).weight(.semibold)
        static let micro = Font.system(.caption2).weight(.semibold)
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: 1.0)
    }
}
