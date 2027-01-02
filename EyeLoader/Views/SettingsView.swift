import SwiftUI

/// Settings hub (Aloha-style): one row per section, each opens its own page (see SettingsPages.swift).
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        GeneralSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "gearshape.fill", color: .gray,
                                       title: "General", subtitle: "Theme, search engine, desktop sites")
                    }
                    NavigationLink {
                        StartPageSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "house.fill", color: .purple,
                                       title: "Start Page", subtitle: "Wallpaper and shortcuts")
                    }
                    NavigationLink {
                        MediaSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "play.rectangle.fill", color: .pink,
                                       title: "Player & Media", subtitle: "Autoplay, Picture in Picture, AirPlay")
                    }
                }

                Section {
                    NavigationLink {
                        AdBlockSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "shield.lefthalf.filled", color: .red,
                                       title: "Ad Blocking", subtitle: "Ads, pop-ups, banners, allowed sites")
                    }
                    NavigationLink {
                        PrivacySettingsPage()
                    } label: {
                        SettingsHubRow(icon: "hand.raised.fill", color: .blue,
                                       title: "Privacy & Data", subtitle: "History, cookies, cache")
                    }
                    NavigationLink {
                        DownloadsSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "arrow.down.circle.fill", color: .green,
                                       title: "Downloads", subtitle: "Clipboard, notifications, files")
                    }
                    NavigationLink {
                        UserscriptsSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "curlybraces", color: .orange,
                                       title: "Userscripts", subtitle: "Tampermonkey-style scripts")
                    }
                    NavigationLink {
                        ToolboxSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "wrench.and.screwdriver.fill", color: .teal,
                                       title: "Toolbox", subtitle: "Quick switches and clean-up")
                    }
                }

                Section {
                    NavigationLink {
                        AboutSettingsPage()
                    } label: {
                        SettingsHubRow(icon: "info.circle.fill", color: .indigo,
                                       title: "About", subtitle: "Version and reset")
                    }
                }
            }
            .settingsPage("Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.textPrimary)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface))
                    }
                    .accessibilityLabel("Close Settings")
                }
            }
        }
    }
}

/// Icon tile + title + one-line summary used by the hub.
struct SettingsHubRow: View {
    let icon: String
    let color: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                Text(subtitle).font(.footnote).foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

extension View {
    /// Shared look of every settings screen.
    func settingsPage(_ title: String) -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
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
