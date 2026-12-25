import SwiftUI

/// Settings hub: brand card on top, then one row per section; each opens its own page (see SettingsPages.swift).
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    brandCard
                }
                .novaRows()

                Section {
                    NavigationLink {
                        GeneralSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "gearshape.fill", color: Theme.textSecondary,
                                       title: "General", subtitle: "Theme, search engine, desktop sites")
                    }
                    NavigationLink {
                        CustomisedSitesPage()
                    } label: {
                        SettingsHubRow(icon: "slider.horizontal.3", color: Theme.brandBlue,
                                       title: "Customised Sites", subtitle: "Review and reset per-site rules")
                    }
                    NavigationLink {
                        StartPageSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "house.fill", color: Theme.brandViolet,
                                       title: "Start Page", subtitle: "Wallpaper and shortcuts")
                    }
                    NavigationLink {
                        MediaSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "play.rectangle.fill", color: Theme.brandCyan,
                                       title: "Player & Media", subtitle: "Autoplay, Picture in Picture, AirPlay")
                    }
                }
                .novaRows()

                Section {
                    NavigationLink {
                        AdBlockSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "shield.lefthalf.filled", color: Theme.danger,
                                       title: "Ad Blocking", subtitle: "Ads, pop-ups, banners, allowed sites")
                    }
                    NavigationLink {
                        PrivacySettingsPage()
                    } label: {
                        SettingsHubRow(icon: "hand.raised.fill", color: Theme.brandBlue,
                                       title: "Privacy & Data", subtitle: "History, cookies, cache")
                    }
                    NavigationLink {
                        DownloadsSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "arrow.down.circle.fill", color: Theme.success,
                                       title: "Downloads", subtitle: "Clipboard, notifications, files")
                    }
                    NavigationLink {
                        UserscriptsSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "curlybraces", color: Theme.brandGold,
                                       title: "Userscripts", subtitle: "Tampermonkey-style scripts")
                    }
                    NavigationLink {
                        ToolboxSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "wrench.and.screwdriver.fill", color: Theme.brandCyan,
                                       title: "Toolbox", subtitle: "Quick switches and clean-up")
                    }
                }
                .novaRows()

                Section {
                    NavigationLink {
                        AboutSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "info.circle.fill", color: Theme.brandViolet,
                                       title: "About", subtitle: "Version and reset")
                    }
                }
                .novaRows()
            }
            .settingsPage("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var brandCard: some View {
        HStack(spacing: Theme.Space.m) {
            NovaLogoMark(size: 58)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text("NovaSurf")
                    .font(Theme.Typo.title)
                    .foregroundColor(Theme.textPrimary)
                Text("A calmer way to explore")
                    .font(Theme.Typo.footnote)
                    .foregroundColor(Theme.textSecondary)
                Text("Version \(AppInfo.versionText)")
                    .font(Theme.Typo.caption)
                    .foregroundColor(Theme.accent)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
            Image(systemName: "sparkle")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(Theme.accent)
                .padding(Theme.Space.s)
                .background(Circle().fill(Theme.accentSoft))
        }
        .padding(Theme.Space.m)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .strokeBorder(Theme.surfaceStroke, lineWidth: 1)
        )
        .novaShadow(.low)
    }
}

/// Icon tile + title + one-line summary used by the hub.
struct SettingsHubRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            NovaIconTile(symbol: icon, tint: color, size: 32)
            VStack(alignment: .leading, spacing: Theme.Space.xxs) {
                Text(title).font(Theme.Typo.body)
                Text(subtitle).font(Theme.Typo.footnote).foregroundColor(Theme.textSecondary)
            }
        }
        .padding(.vertical, Theme.Space.xs)
    }
}

extension View {
    /// Shared look of every settings screen.
    func settingsPage(_ title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .tint(Theme.accent)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }

    /// "Done" message alert driven by an optional string.
    func infoAlert(_ message: Binding<String?>) -> some View {
        alert("Done", isPresented: Binding(
            get: { message.wrappedValue != nil },
            set: { shown in if !shown { message.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}
