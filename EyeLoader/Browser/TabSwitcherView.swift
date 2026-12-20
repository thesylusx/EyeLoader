import SwiftUI

/// Tab overview built bottom-up for thumb reach: the cards sit at the bottom of the screen (the newest row nearest
/// the thumb) and every action (menu, tab count, new tab, Done) lives in a floating bar at the bottom.
struct TabSwitcherView: View {
    @EnvironmentObject private var browser: BrowserManager
    @Environment(\.dismiss) private var dismiss

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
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
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                    // Few tabs: the grid is pinned to the bottom (thumb side). Many tabs: it scrolls normally.
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .bottom)
                    .animation(Motion.standard, value: browser.tabs.map { $0.id })
                }
                .onAppear {
                    DispatchQueue.main.async { scrollToActive(proxy) }
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
    }

    private func scrollToActive(_ proxy: ScrollViewProxy) {
        let target = browser.tabs.last(where: { $0.id == browser.activeTabID })?.id ?? browser.tabs.last?.id
        if let target { proxy.scrollTo(target, anchor: .center) }
    }

    /// Floating bottom bar: menu (left), tab count (middle), new tab + Done (right). All 44 pt tap targets.
    private var bottomBar: some View {
        HStack(spacing: 10) {
            Menu {
                Button {
                    if let active = browser.activeTab {
                        browser.duplicateTab(active)
                    }
                } label: {
                    Label("Duplicate Active Tab", systemImage: "plus.square.on.square")
                }

                Button {
                    browser.restoreRecentlyClosed()
                } label: {
                    Label("Undo Close Tab", systemImage: "arrow.uturn.backward")
                }
                .disabled(browser.recentlyClosedTabs.isEmpty)

                Menu {
                    ForEach(browser.recentlyClosedTabs) { item in
                        Button {
                            browser.restoreRecentlyClosed(item.id)
                        } label: {
                            Label(item.title, systemImage: "clock.arrow.circlepath")
                        }
                    }
                } label: {
                    Label("Recently Closed", systemImage: "clock")
                }
                .disabled(browser.recentlyClosedTabs.isEmpty)

                Divider()

                Button(role: .destructive) {
                    browser.closeAll()
                    dismiss()
                } label: {
                    Label("Close All Tabs", systemImage: "xmark.bin")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }

            Spacer(minLength: 0)

            Text(browser.tabs.count == 1 ? "1 Tab" : "\(browser.tabs.count) Tabs")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
                .animation(Motion.standard, value: browser.tabs.count)

            Spacer(minLength: 0)

            Button {
                browser.newTab()
                dismiss()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: { dismiss() }) {
                Text("Done")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background(Capsule().fill(Theme.accent))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.surfaceStroke, lineWidth: 1)
        )
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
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
