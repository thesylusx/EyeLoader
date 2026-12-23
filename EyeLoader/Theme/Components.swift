import SwiftUI
import UIKit

// Shared building blocks of the NovaSurf look. Tokens live in AppTheme.swift (Theme.Space / Radius / Typo),
// timings in Motion.swift. Screens use these instead of re-drawing the same capsule / card / empty state.

// MARK: - Haptics

enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

// MARK: - Press feedback

/// Soft scale + fade while a button is held down.
struct NovaPressStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(Motion.spring, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == NovaPressStyle {
    static var novaPress: NovaPressStyle { NovaPressStyle() }
}

// MARK: - Elevation

enum NovaElevation {
    case low, card, floating
}

struct NovaShadowModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let level: NovaElevation

    private var params: (radius: CGFloat, y: CGFloat, opacity: Double) {
        let dark = scheme == .dark
        switch level {
        case .low: return (6, 2, dark ? 0.30 : 0.05)
        case .card: return (14, 5, dark ? 0.36 : 0.08)
        case .floating: return (26, 10, dark ? 0.50 : 0.14)
        }
    }

    func body(content: Content) -> some View {
        content.shadow(color: Color.black.opacity(params.opacity), radius: params.radius, x: 0, y: params.y)
    }
}

extension View {
    func novaShadow(_ level: NovaElevation = .card) -> some View {
        modifier(NovaShadowModifier(level: level))
    }

    /// Solid surface + hairline stroke in any shape.
    func novaSurface<S: InsettableShape>(_ shape: S,
                                         fill: Color = Theme.surface,
                                         stroke: Color = Theme.surfaceStroke) -> some View {
        background(shape.fill(fill))
            .overlay(shape.strokeBorder(stroke, lineWidth: 1))
    }

    /// Translucent material surface (floating controls over content).
    func novaGlass<S: InsettableShape>(_ shape: S) -> some View {
        background(.ultraThinMaterial, in: shape)
            .overlay(shape.strokeBorder(Theme.surfaceStroke.opacity(0.7), lineWidth: 1))
    }

    /// Row background shared by Settings / Library lists (same surface as the cards).
    func novaRows() -> some View {
        listRowBackground(Theme.surface)
    }
}

// MARK: - Brand

/// NovaSurf brand mark: a luminous globe wrapped by a fast ocean wave.
struct NovaLogoMark: View {
    var size: CGFloat = 32

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [
                        Color(red: 7/255, green: 17/255, blue: 47/255),
                        Color(red: 17/255, green: 27/255, blue: 75/255),
                        Color(red: 36/255, green: 18/255, blue: 76/255)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(red: 85/255, green: 232/255, blue: 1), Color(red: 23/255, green: 105/255, blue: 232/255)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.48, height: size * 0.48)
                .overlay(Circle().stroke(Color.white.opacity(0.65), lineWidth: max(0.6, size * 0.018)))
                .offset(x: size * 0.07, y: size * 0.02)
            Image(systemName: "water.waves")
                .font(.system(size: size * 0.57, weight: .black))
                .symbolRenderingMode(.palette)
                .foregroundStyle(Color.white, Color(red: 93/255, green: 235/255, blue: 1))
                .shadow(color: Color(red: 22/255, green: 185/255, blue: 1).opacity(0.7), radius: size * 0.12)
                .rotationEffect(.degrees(-24))
                .offset(x: -size * 0.01, y: size * 0.04)
            Circle()
                .fill(Color(red: 1, green: 211/255, blue: 106/255))
                .frame(width: size * 0.075, height: size * 0.075)
                .shadow(color: Color(red: 1, green: 179/255, blue: 71/255), radius: size * 0.1)
                .offset(x: size * 0.34, y: -size * 0.29)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
        .shadow(color: Color(red: 22/255, green: 124/255, blue: 1).opacity(0.28), radius: size * 0.22, x: 0, y: size * 0.08)
        .accessibilityLabel("NovaSurf")
    }
}

struct NovaWordmark: View {
    var size: CGFloat = 28
    var color: Color = Theme.textPrimary

    var body: some View {
        HStack(spacing: 8) {
            NovaLogoMark(size: size)
            Text("NovaSurf")
                .font(Theme.Typo.headline)
                .foregroundColor(color)
        }
    }
}

/// Rounded gradient icon tile (settings hub, menu groups, quick cards).
struct NovaIconTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 30

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(shape.fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.68)],
                                                  startPoint: .topLeading,
                                                  endPoint: .bottomTrailing)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5))
    }
}

/// App version text, e.g. "0.4.1 (27)".
enum AppInfo {
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

// MARK: - Empty state

struct NovaEmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            ZStack {
                Circle().fill(Theme.accentSoft)
                    .frame(width: 84, height: 84)
                Image(systemName: icon)
                    .font(.system(size: 34, weight: .light))
                    .foregroundStyle(Theme.accentGradient)
            }
            Text(title)
                .font(Theme.Typo.headline)
                .foregroundColor(Theme.textPrimary)
            if let message {
                Text(message)
                    .font(Theme.Typo.subheadline)
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Segmented control

/// Pill segmented control with a sliding accent highlight and optional count badges.
struct NovaSegmented<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let title: (T) -> String
    var badge: (T) -> Int? = { _ in nil }

    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { option in
                segment(option)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.fill))
    }

    private func segment(_ option: T) -> some View {
        let selected = option == selection
        return Button {
            Haptics.select()
            withAnimation(Motion.spring) { selection = option }
        } label: {
            HStack(spacing: 5) {
                Text(title(option))
                    .font(Theme.Typo.subheadlineStrong)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let count = badge(option), count > 0 {
                    Text("\(count)")
                        .font(Theme.Typo.micro)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(selected ? Color.white.opacity(0.25) : Theme.accentSoft))
                }
            }
            .foregroundColor(selected ? .white : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background {
                if selected {
                    Capsule()
                        .fill(Theme.accentGradient)
                        .matchedGeometryEffect(id: "segment-highlight", in: highlight)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Site icons (cached favicons)

final class FaviconCache {
    static let shared = FaviconCache()
    private let memory = NSCache<NSString, UIImage>()

    func image(for host: String) -> UIImage? {
        memory.object(forKey: host as NSString)
    }

    func store(_ image: UIImage, for host: String) {
        memory.setObject(image, forKey: host as NSString)
    }
}

final class FaviconLoader: ObservableObject {
    @Published var image: UIImage?
    private var task: Task<Void, Never>?

    func load(host: String?) {
        guard let host, !host.isEmpty else { return }
        if let cached = FaviconCache.shared.image(for: host) {
            image = cached
            return
        }
        guard let url = URL(string: "https://www.google.com/s2/favicons?sz=128&domain=\(host)") else { return }
        task?.cancel()
        task = Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let loaded = UIImage(data: data),
                  !Task.isCancelled else { return }
            FaviconCache.shared.store(loaded, for: host)
            await MainActor.run { self?.image = loaded }
        }
    }

    deinit { task?.cancel() }
}

/// Site icon with a colored letter tile as fallback. Icons are kept in memory, so scrolling and re-opening
/// the start page does not flash.
struct SiteIcon: View {
    let url: URL?
    var title: String = ""
    var size: CGFloat = 40

    @StateObject private var loader = FaviconLoader()

    private static let palette: [Color] = [
        Color(red: 0.20, green: 0.52, blue: 0.96),
        Color(red: 0.90, green: 0.30, blue: 0.35),
        Color(red: 0.20, green: 0.70, blue: 0.50),
        Color(red: 0.95, green: 0.60, blue: 0.15),
        Color(red: 0.58, green: 0.38, blue: 0.90),
        Color(red: 0.15, green: 0.65, blue: 0.80)
    ]

    private var seed: String {
        title.isEmpty ? (url?.host ?? "?") : title
    }

    private var letter: String {
        String(seed.replacingOccurrences(of: "www.", with: "").prefix(1)).uppercased()
    }

    private var tint: Color {
        let sum = seed.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Self.palette[sum % Self.palette.count]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        ZStack {
            shape.fill(Theme.surface)
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.22)
            } else {
                Text(letter)
                    .font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                    .foregroundColor(tint)
            }
        }
        .frame(width: size, height: size)
        .overlay(shape.strokeBorder(Theme.surfaceStroke, lineWidth: 1))
        .onAppear { loader.load(host: url?.host) }
    }
}
