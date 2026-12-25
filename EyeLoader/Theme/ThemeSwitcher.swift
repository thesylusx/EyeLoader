import SwiftUI
import UIKit

/// Top-bar button. Tap = cycle System -> Light -> Dark. Long-press = open bottom sheet.
struct ThemeSwitcherButton: View {
    @EnvironmentObject private var themeManager: ThemeManager
    var onLongPress: () -> Void = {}

    var body: some View {
        Image(systemName: themeManager.mode.icon)
            .font(Theme.Typo.headline)
            .foregroundColor(Theme.accent)
            .frame(width: 40, height: 40)
            .background(Circle().fill(Theme.surface))
            .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
            .contentShape(Circle())
            .onTapGesture {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(Motion.standard) {
                    themeManager.cycle()
                }
            }
            .onLongPressGesture(minimumDuration: 0.4) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                onLongPress()
            }
            .accessibilityLabel("Theme: \(themeManager.mode.title)")
    }
}

/// Three-way picker used in Settings and the bottom sheet.
struct ThemeModePicker: View {
    @EnvironmentObject private var themeManager: ThemeManager

    var body: some View {
        HStack(spacing: Theme.Space.s) {
            ForEach(ThemeMode.allCases) { mode in
                let selected = themeManager.mode == mode
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(Motion.standard) {
                        themeManager.mode = mode
                    }
                } label: {
                    VStack(spacing: Theme.Space.xs) {
                        Image(systemName: mode.icon)
                            .font(Theme.Typo.title)
                        Text(mode.title)
                            .font(Theme.Typo.captionStrong)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Theme.Space.m)
                    .foregroundColor(selected ? Color.white : Theme.textPrimary)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.Radius.m, style: .continuous)
                            .fill(selected ? Theme.accentGradient : Theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.surfaceStroke, lineWidth: selected ? 0 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Bottom sheet content for quick theme switching.
struct ThemeQuickSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Text("Appearance")
                .font(Theme.Typo.headline)
                .foregroundColor(Theme.textPrimary)
            ThemeModePicker()
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
    }
}
