import SwiftUI

struct TabSwitcherView: View {
    @EnvironmentObject private var browser: BrowserManager
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(browser.tabs) { tab in
                        TabCard(
                            tab: tab,
                            isActive: tab.id == browser.activeTabID,
                            onSelect: {
                                browser.select(tab)
                                dismiss()
                            },
                            onClose: { browser.closeTab(tab) }
                        )
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    }
                }
                .padding(16)
                .animation(Motion.standard, value: browser.tabs.map { $0.id })
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("\(browser.tabs.count) Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button(role: .destructive) {
                            browser.closeAll()
                            dismiss()
                        } label: {
                            Label("Close All Tabs", systemImage: "xmark.bin")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        browser.newTab()
                        dismiss()
                    } label: {
                        Image(systemName: "plus")
                    }
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

private struct TabCard: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    /// Horizontal drag of the card (only leftwards). Swiping right-to-left past the threshold closes the tab.
    @State private var dragX: CGFloat = 0

    private let closeThreshold: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Text(tab.isHome ? "New Tab" : tab.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundColor(Theme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            Text(subtitle)
                .font(.system(size: 12))
                .foregroundColor(Theme.textSecondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(height: 110)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActive ? Theme.accent : Theme.surfaceStroke, lineWidth: isActive ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture(perform: onSelect)
        .offset(x: dragX)
        .opacity(1 - min(0.6, Double(abs(dragX)) / 260))
        .simultaneousGesture(swipeToClose)
    }

    private var swipeToClose: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                // Only horizontal drags: vertical ones belong to the scroll view.
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                dragX = min(0, value.translation.width)
            }
            .onEnded { value in
                let horizontal = abs(value.translation.width) > abs(value.translation.height)
                if horizontal && value.translation.width < -closeThreshold {
                    withAnimation(Motion.standard) { dragX = -420 }
                    // Remove the card only after the slide-out finished, so it never snaps away.
                    DispatchQueue.main.asyncAfter(deadline: .now() + Motion.standardDuration) { onClose() }
                } else {
                    withAnimation(Motion.spring) { dragX = 0 }
                }
            }
    }

    private var subtitle: String {
        if tab.isHome { return "Start page" }
        return tab.url?.host ?? ""
    }
}
