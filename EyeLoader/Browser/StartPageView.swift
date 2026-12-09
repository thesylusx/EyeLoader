import SwiftUI

/// New-tab page with the quick shortcuts grid.
struct StartPageView: View {
    @ObservedObject var tab: BrowserTab
    @EnvironmentObject private var browser: BrowserManager
    @EnvironmentObject private var shortcuts: ShortcutStore

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 4)
    private let palette: [Color] = [
        Color(red: 0.20, green: 0.52, blue: 0.96),
        Color(red: 0.90, green: 0.30, blue: 0.35),
        Color(red: 0.20, green: 0.70, blue: 0.50),
        Color(red: 0.95, green: 0.60, blue: 0.15),
        Color(red: 0.58, green: 0.38, blue: 0.90),
        Color(red: 0.15, green: 0.65, blue: 0.80)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("EyeLoader")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.textPrimary)
                    Text("Search or enter an address above")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textSecondary)
                }

                if shortcuts.items.isEmpty {
                    Text("No shortcuts. Add one from Library > Bookmarks (long-press > Add to Shortcuts), or reset in Settings.")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textSecondary)
                } else {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(shortcuts.items) { item in
                            tile(item)
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background)
    }

    private func tile(_ item: Shortcut) -> some View {
        Button {
            tab.load(item.url)
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(color(for: item.title))
                    Text(String(item.title.prefix(1)).uppercased())
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }
                .frame(width: 62, height: 62)

                Text(item.title)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                browser.newTab(url: item.url)
            } label: {
                Label("Open in New Tab", systemImage: "plus.square.on.square")
            }
            Button(role: .destructive) {
                shortcuts.remove(item)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    private func color(for title: String) -> Color {
        let sum = title.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return palette[sum % palette.count]
    }
}
