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

// MARK: - Color tokens

enum Theme {
    static let background    = dynamic(light: 0xF2F2F7, dark: 0x0B0B0F)
    static let surface       = dynamic(light: 0xFFFFFF, dark: 0x1A1A22)
    static let surfaceStroke = dynamic(light: 0xE2E2E8, dark: 0x2A2A34)
    static let textPrimary   = dynamic(light: 0x111114, dark: 0xF5F5F7)
    static let textSecondary = dynamic(light: 0x6B6B76, dark: 0x9A9AA6)
    static let accent        = dynamic(light: 0x0A84FF, dark: 0x4DA3FF)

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
