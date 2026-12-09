import SwiftUI

struct RootView: View {
    @EnvironmentObject private var themeManager: ThemeManager
    @State private var showSettings = false
    @State private var showThemeSheet = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                placeholder
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.mode.colorScheme)
        }
        .sheet(isPresented: $showThemeSheet) {
            ThemeQuickSheet()
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.mode.colorScheme)
                .presentationDetents([.height(210)])
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Text("EyeLoader")
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .foregroundColor(Theme.textPrimary)

            Spacer()

            ThemeSwitcherButton(onLongPress: { showThemeSheet = true })

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var placeholder: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "safari")
                .font(.system(size: 54, weight: .light))
                .foregroundColor(Theme.accent)
            Text("Browser comes in M2")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
            Text("Tap the top-bar icon to switch theme.\nLong-press it for the quick sheet.")
                .font(.system(size: 14))
                .multilineTextAlignment(.center)
                .foregroundColor(Theme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
