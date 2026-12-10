import SwiftUI
import UIKit

/// Top-bar button. Tap = cycle System -> Light -> Dark. Long-press = open bottom sheet.
struct ThemeSwitcherButton: View {
    @EnvironmentObject private var themeManager: ThemeManager
    var onLongPress: () -> Void = {}

    var body: some View {
        Image(systemName: themeManager.mode.icon)
            .font(.system(size: 17, weight: .semibold))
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
        HStack(spacing: 10) {
            ForEach(ThemeMode.allCases) { mode in
                let selected = themeManager.mode == mode
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(Motion.standard) {
                        themeManager.mode = mode
                    }
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: mode.icon)
                            .font(.system(size: 20, weight: .semibold))
                        Text(mode.title)
                            .font(.system(size: 13, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .foregroundColor(selected ? Color.white : Theme.textPrimary)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(selected ? Theme.accent : Theme.surface)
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
        VStack(alignment: .leading, spacing: 16) {
            Text("Appearance")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
            ThemeModePicker()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background.ignoresSafeArea())
    }
}
