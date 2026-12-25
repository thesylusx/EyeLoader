import SwiftUI

/// Tab overview built bottom-up for thumb reach: the cards sit at the bottom of the screen (the newest row nearest
/// the thumb) and every action (menu, tab count, new tab, Done) lives in a floating bar at the bottom.
struct TabSwitcherView: View {
    @EnvironmentObject private var browser: BrowserManager
    @Environment(\.dismiss) private var dismiss
    @State private var isListLayout = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Tabs")
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .foregroundColor(Theme.textPrimary)
                                Text(browser.tabs.count == 1 ? "1 open page" : "\(browser.tabs.count) open pages")
                                    .font(Theme.Typo.footnote)
                                    .foregroundColor(Theme.textSecondary)
                            }
                            Spacer()
                            Picker("Tab layout", selection: $isListLayout) {
                                Image(systemName: "square.grid.2x2").tag(false)
                                Image(systemName: "list.bullet").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 112)
                            .accessibilityLabel("Tab layout")
                        }
                        if isListLayout {
                            LazyVStack(spacing: 10) {
                                ForEach(browser.tabs) { tab in
                                    TabListRow(
                                        tab: tab,
                                        isActive: tab.id == browser.activeTabID,
                                        onSelect: {
                                            browser.select(tab)
                                            dismiss()
                                        },
                                        onClose: { browser.closeTab(tab) },
                                        onTogglePin: { browser.togglePin(tab) }
                                    )
                                    .id(tab.id)
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                        } else {
                            LazyVGrid(columns: columns, spacing: 12) {
                                // Keep the newest tab nearest the bottom for one-handed use.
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
                                        onClose: { browser.closeTab(tab) },
                                        onTogglePin: { browser.togglePin(tab) }
                                    )
                                    .id(tab.id)
                                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 16)
                    .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .bottom)
                    .animation(Motion.standard, value: browser.tabs.map { $0.id })
                    .animation(Motion.standard, value: isListLayout)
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
                    browser.restoreRecentlyClosed()
                    dismiss()
                } label: {
                    Label("Undo Close Tab", systemImage: "arrow.uturn.backward")
                }
                .disabled(browser.recentlyClosedTabs.isEmpty)

                Menu {
                    ForEach(browser.recentlyClosedTabs) { item in
                        Button {
                            browser.restoreRecentlyClosed(item.id)
                            dismiss()
                        } label: {
                            Label(item.title.isEmpty ? "New Tab" : item.title, systemImage: "clock.arrow.circlepath")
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
                    Label(browser.tabs.contains(where: { $0.isPinned }) ? "Close Unpinned Tabs" : "Close All Tabs", systemImage: "xmark.bin")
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

private struct TabListRow: View {
    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    let onTogglePin: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if !tab.isHome, let url = tab.url {
                SiteIcon(url: url, title: tab.title, size: 38)
            } else {
                NovaLogoMark(size: 38)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(tab.isHome ? "New Tab" : tab.title)
                    .font(Theme.Typo.subheadlineStrong)
                    .foregroundColor(Theme.textPrimary)
                    .lineLimit(1)
                Text(tab.isHome ? "Start page" : (tab.url?.host ?? ""))
                    .font(Theme.Typo.caption)
                    .foregroundColor(Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if isActive {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.accent)
            }
            if tab.isPinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.accent)
                    .accessibilityLabel("Pinned")
            } else {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.fill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close Tab")
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .fill(isActive ? Theme.accentSoft : Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous)
                .strokeBorder(isActive ? Theme.accent : Theme.surfaceStroke, lineWidth: isActive ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.l, style: .continuous))
        .onTapGesture(perform: onSelect)
        .contextMenu {
            Button(action: onTogglePin) {
                Label(tab.isPinned ? "Unpin Tab" : "Pin Tab",
                      systemImage: tab.isPinned ? "pin.slash" : "pin")
            }
            if !tab.isPinned {
                Button(role: .destructive, action: onClose) {
                    Label("Close Tab", systemImage: "xmark")
                }
            }
        }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

private struct TabCard: View {
    static let height: CGFloat = 118

    @ObservedObject var tab: BrowserTab
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    let onTogglePin: () -> Void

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

                if tab.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.accent)
                        .frame(width: 32, height: 32)
                        .accessibilityLabel("Pinned")
                } else {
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
        .contextMenu {
            Button(action: onTogglePin) {
                Label(tab.isPinned ? "Unpin Tab" : "Pin Tab",
                      systemImage: tab.isPinned ? "pin.slash" : "pin")
            }
            if !tab.isPinned {
                Button(role: .destructive, action: onClose) {
                    Label("Close Tab", systemImage: "xmark")
                }
            }
        }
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
                guard !tab.isPinned,
                      abs(value.translation.width) > abs(value.translation.height) else { return }
                dragX = min(0, value.translation.width)
            }
            .onEnded { value in
                let horizontal = abs(value.translation.width) > abs(value.translation.height)
                if !tab.isPinned && horizontal && value.translation.width < -closeThreshold {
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
