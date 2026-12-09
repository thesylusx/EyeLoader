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

// MARK: - Color tokens (purple accent, deep dark surfaces)

enum Theme {
    static let background    = dynamic(light: 0xF4F3FA, dark: 0x0E0E12)
    static let surface       = dynamic(light: 0xFFFFFF, dark: 0x1B1B22)
    static let surfaceStroke = dynamic(light: 0xE4E2F0, dark: 0x2C2C38)
    static let textPrimary   = dynamic(light: 0x15141C, dark: 0xF5F5F8)
    static let textSecondary = dynamic(light: 0x6E6B80, dark: 0x9C9AAE)
    static let accent        = dynamic(light: 0x6C47FF, dark: 0x8F73FF)

    // Start-page hero gradient (used when no custom wallpaper is set)
    static let heroTop       = dynamic(light: 0xD9D0FF, dark: 0x2A1A5E)
    static let heroBottom    = dynamic(light: 0xF4F3FA, dark: 0x0E0E12)

    static let accentGradient = LinearGradient(
        colors: [Color(uiColor: UIColor(hex: 0x8F73FF)), Color(uiColor: UIColor(hex: 0x5B3BEF))],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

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
