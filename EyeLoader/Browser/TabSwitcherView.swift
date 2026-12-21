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
                        // With an odd count the empty cell goes first, so the grid is packed from the bottom:
                        // closing a tab never moves the tabs after it, and older tabs only move right or down.
                        if browser.tabs.count % 2 == 1 {
                            Color.clear
                                .frame(height: TabCard.height)
                                .accessibilityHidden(true)
                                .transition(.identity)
                        }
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
                Button(role: .destructive) {
                    browser.closeAll()
                    dismiss()
                } label: {
                    Label("Close All Tabs", systemImage: "xmark.bin")
                }
            } label: {
                barIcon("ellipsis")
            }
            .accessibilityLabel("More")

            Spacer(minLength: 0)

            Text(browser.tabs.count == 1 ? "1 Tab" : "\(browser.tabs.count) Tabs")
                .font(Theme.Typo.subheadlineStrong)
                .monospacedDigit()
                .foregroundColor(Theme.textPrimary)
                .animation(Motion.standard, value: browser.tabs.count)

            Spacer(minLength: 0)

            Button {
                browser.newTab()
                dismiss()
            } label: {
                barIcon("plus")
            }
            .buttonStyle(.novaPress)
            .accessibilityLabel("New Tab")

            Button(action: { dismiss() }) {
                Text("Done")
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(.white)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(Capsule().fill(Theme.accentGradient))
            }
            .buttonStyle(.novaPress)
        }
        .padding(8)
        .novaGlass(Capsule())
        .novaShadow(.floating)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func barIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(Theme.textPrimary)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Theme.fill))
            .contentShape(Circle())
    }
}

private struct TabCard: View {
    static let height: CGFloat = 118

    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    /// Horizontal drag of the card (only leftwards). Swiping right-to-left past the threshold closes the tab.
    @State private var dragX: CGFloat = 0
    /// True while the card slides out, so a second tap cannot act on it.
    @State private var isClosing = false

    private let closeThreshold: CGFloat = 90

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !tab.isHome, let url = tab.url {
                    SiteIcon(url: url, title: tab.title, size: 30)
                } else {
                    NovaLogoMark(size: 30)
                }

                Spacer(minLength: 0)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Theme.fill))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Tab")
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 2) {
                Text(tab.isHome ? "New Tab" : tab.title)
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(Theme.Typo.caption)
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .padding(12)
        .frame(height: Self.height)
        .background(shape.fill(isActive ? Theme.accentSoft : Color.clear))
        .background(shape.fill(Theme.surface))
        .overlay(
            shape.strokeBorder(isActive ? Theme.accent : Theme.surfaceStroke, lineWidth: isActive ? 2 : 1)
        )
        .novaShadow(.low)
        .contentShape(shape)
        .onTapGesture(perform: onSelect)
        .offset(x: dragX)
        .opacity(1 - min(0.6, Double(abs(dragX)) / 260))
        .simultaneousGesture(swipeToClose)
        .allowsHitTesting(!isClosing)
        .accessibilityAddTraits(isActive ? .isSelected : [])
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
                    isClosing = true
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
