import SwiftUI

/// Tab overview keeps groups at the top, ungrouped tabs below, and the action bar within thumb reach.
struct TabSwitcherView: View {
    @EnvironmentObject private var browser: BrowserManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var draggedTabID: UUID?
    @State private var dropTargetTabID: UUID?
    @State private var showGroupEditor = false
    @State private var editingGroupID: UUID?
    @State private var groupNameDraft = ""
    @State private var groupPendingDeletion: UUID?
    @State private var showDeleteGroupConfirmation = false

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var ungroupedTabs: [BrowserTab] {
        browser.tabs.filter { tab in tab.groupID == nil }
    }

    private var orderedGroups: [TabGroup] {
        browser.groups.sorted { lhs, rhs in
            lhs.sortOrder < rhs.sortOrder
        }
    }

    private func tabs(in group: TabGroup) -> [BrowserTab] {
        browser.tabs.filter { tab in
            tab.groupID == group.id
        }
    }

    private var ungroupedSection: some View {
        Group {
            if !ungroupedTabs.isEmpty {
                sectionHeading("Ungrouped", count: ungroupedTabs.count)
                tabGrid(ungroupedTabs)
            }
        }
    }

    private var groupSections: some View {
        ForEach(orderedGroups) { group in
            groupSection(group)
        }
    }

    private func groupSection(_ group: TabGroup) -> some View {
        let groupTabs = tabs(in: group)
        return VStack(alignment: .leading, spacing: 12) {
            groupHeader(group, count: groupTabs.count)
            if !group.isCollapsed {
                if groupTabs.isEmpty {
                    Text("No tabs in this group")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 14)
                } else {
                    tabGrid(groupTabs)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.surfaceStroke.opacity(0.9), lineWidth: 1.4)
        )
    }

    private func tabSections(minHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            groupSections
            ungroupedSection
            // Bottom anchor keeps the newest/ungrouped cards near the thumb when the list is long.
            Color.clear
                .frame(height: 1)
                .id("tab-switcher-bottom")
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .bottom)
        .animation(Motion.standard, value: browser.tabs.map { $0.id })
        .animation(Motion.standard, value: browser.groups)
        .onDrop(of: ["public.text"], isTargeted: nil, perform: { _ in
            resetReorderState()
            return true
        })
    }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView {
                    tabSections(minHeight: geo.size.height)
                }
                .onAppear {
                    // Start at the bottom on every open, without expanding any collapsed group.
                    DispatchQueue.main.async {
                        proxy.scrollTo("tab-switcher-bottom", anchor: .bottom)
                    }
                }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        .sheet(isPresented: $showGroupEditor) {
            NavigationStack {
                Form {
                    TextField("Group name", text: $groupNameDraft)
                        .textInputAutocapitalization(.words)
                }
                .navigationTitle(editingGroupID == nil ? "New Tab Group" : "Rename Group")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showGroupEditor = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            if let id = editingGroupID {
                                browser.renameGroup(id, to: groupNameDraft)
                            } else {
                                browser.createGroup(name: groupNameDraft)
                            }
                            showGroupEditor = false
                        }
                        .disabled(groupNameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .presentationDetents([.height(220)])
        }
        .confirmationDialog(
            "Delete this tab group?",
            isPresented: $showDeleteGroupConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Group", role: .destructive) {
                if let id = groupPendingDeletion { browser.deleteGroup(id) }
                groupPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) { groupPendingDeletion = nil }
        } message: {
            Text("Its tabs will stay open and move to Ungrouped.")
        }
        .onChange(of: scenePhase) { phase in
            if phase != .active { resetReorderState() }
        }
        .onDisappear { resetReorderState() }
    }

    private func resetReorderState() {
        draggedTabID = nil
        dropTargetTabID = nil
    }

    private func sectionHeading(_ title: String, count: Int) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
            Spacer()
            Text("\(count)")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(Theme.textSecondary)
        }
    }

    private func tabGrid(_ tabs: [BrowserTab]) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(tabs) { tab in
                TabCard(
                    tab: tab,
                    draggedTabID: $draggedTabID,
                    dropTargetTabID: $dropTargetTabID,
                    isActive: tab.id == browser.activeTabID,
                    onSelect: {
                        browser.select(tab)
                        dismiss()
                    },
                    onClose: { browser.closeTab(tab) }
                )
                .id(tab.id)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
    }

    private func groupHeader(_ group: TabGroup, count: Int) -> some View {
        let orderedGroups = browser.groups.sorted { $0.sortOrder < $1.sortOrder }
        let index = orderedGroups.firstIndex(where: { $0.id == group.id }) ?? 0

        return HStack(spacing: 10) {
            Button {
                browser.toggleGroupCollapsed(group.id)
            } label: {
                Image(systemName: group.isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Theme.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.accent.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(group.isCollapsed ? "Expand \(group.name)" : "Collapse \(group.name)")

            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                Text(count == 1 ? "1 tab" : "\(count) tabs")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.textSecondary)
            }

            Spacer()

            Menu {
                Button("Rename Group") {
                    editingGroupID = group.id
                    groupNameDraft = group.name
                    showGroupEditor = true
                }

                Button("Move Group Up") {
                    browser.reorderGroup(group.id, to: index - 1)
                }
                .disabled(index == 0)

                Button("Move Group Down") {
                    browser.reorderGroup(group.id, to: index + 1)
                }
                .disabled(index == orderedGroups.count - 1)

                Divider()

                Button(role: .destructive) {
                    groupPendingDeletion = group.id
                    showDeleteGroupConfirmation = true
                } label: {
                    Label("Delete Group", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Theme.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.background.opacity(0.75)))
                    .overlay(Circle().stroke(Theme.surfaceStroke, lineWidth: 1))
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 2)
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

                Button {
                    editingGroupID = nil
                    groupNameDraft = ""
                    showGroupEditor = true
                } label: {
                    Label("Create Tab Group", systemImage: "folder.badge.plus")
                }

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

                if let active = browser.activeTab {
                    Button {
                        browser.reorderTab(active.id, to: 0)
                    } label: {
                        Label("Move Active Tab to Beginning", systemImage: "arrow.up.to.line")
                    }
                    .disabled(browser.tabs.first?.id == active.id)

                    Button {
                        browser.reorderTab(active.id, to: browser.tabs.count - 1)
                    } label: {
                        Label("Move Active Tab to End", systemImage: "arrow.down.to.line")
                    }
                    .disabled(browser.tabs.last?.id == active.id)
                }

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
    @EnvironmentObject private var browser: BrowserManager
    @Binding var draggedTabID: UUID?
    @Binding var dropTargetTabID: UUID?
    let isActive: Bool
    let onSelect: () -> Void
    let onClose: () -> Void

    /// Horizontal drag of the card (only leftwards). Swiping right-to-left past the threshold closes the tab.
    @State private var dragX: CGFloat = 0

    private let closeThreshold: CGFloat = 90

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .frame(width: 28, height: 30)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Reorder tab")
                    .accessibilityHint("Drag this handle onto another tab to change its position")
                    .onDrag {
                        draggedTabID = tab.id
                        dropTargetTabID = tab.id
                        return NSItemProvider(object: tab.id.uuidString as NSString)
                    }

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
        .padding(14)
        .frame(height: 116)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    dropTargetTabID == tab.id ? Theme.accent : (isActive ? Theme.accent : Theme.surfaceStroke),
                    lineWidth: dropTargetTabID == tab.id ? 3 : (isActive ? 2.5 : 1.4)
                )
        )
        .shadow(color: .black.opacity(isActive ? 0.12 : 0.07), radius: isActive ? 9 : 5, x: 0, y: 3)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture(perform: onSelect)
        .offset(x: dragX)
        .opacity(1 - min(0.6, Double(abs(dragX)) / 260))
        .simultaneousGesture(swipeToClose)
        .onDrop(
            of: ["public.text"],
            delegate: TabCardDropDelegate(
                targetTabID: tab.id,
                browser: browser,
                draggedTabID: $draggedTabID,
                dropTargetTabID: $dropTargetTabID
            )
        )
        .contextMenu {
            Menu {
                Button {
                    browser.moveTab(tab.id, toGroup: nil)
                } label: {
                    Label("Ungrouped", systemImage: "tray")
                }
                .disabled(tab.groupID == nil)

                ForEach(browser.groups.sorted { $0.sortOrder < $1.sortOrder }) { group in
                    Button {
                        browser.moveTab(tab.id, toGroup: group.id)
                    } label: {
                        Label(group.name, systemImage: "folder")
                    }
                    .disabled(tab.groupID == group.id)
                }
            } label: {
                Label("Move to Group", systemImage: "folder")
            }
        }
        .accessibilityAction(named: Text("Move to Beginning")) {
            browser.reorderTab(tab.id, to: 0)
        }
        .accessibilityAction(named: Text("Move to End")) {
            browser.reorderTab(tab.id, to: browser.tabs.count - 1)
        }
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

/// Handles native iOS drag-and-drop reordering. The dragged tab is identified by UUID;
/// each hovered card becomes the insertion target. BrowserManager keeps the sole tab order.
private struct TabCardDropDelegate: DropDelegate {
    let targetTabID: UUID
    let browser: BrowserManager
    @Binding var draggedTabID: UUID?
    @Binding var dropTargetTabID: UUID?

    func validateDrop(info: DropInfo) -> Bool {
        guard let draggedTabID = draggedTabID else { return false }
        guard let sourceTab = browser.tabs.first(where: { $0.id == draggedTabID }),
              let targetTab = browser.tabs.first(where: { $0.id == targetTabID }) else { return false }
        return draggedTabID != targetTabID && sourceTab.groupID == targetTab.groupID
    }

    func dropEntered(info: DropInfo) {
        guard let draggedID = draggedTabID,
              draggedID != targetTabID,
              let sourceTab = browser.tabs.first(where: { $0.id == draggedID }),
              let targetTab = browser.tabs.first(where: { $0.id == targetTabID }),
              sourceTab.groupID == targetTab.groupID,
              let source = browser.tabs.firstIndex(where: { $0.id == draggedID }),
              let target = browser.tabs.firstIndex(where: { $0.id == targetTabID }) else { return }

        // Drop onto a card means "place before this card". Removing an earlier
        // source shifts the target one index left, so adjust the final insertion index.
        let destination = source < target ? target - 1 : target
        guard source != destination else {
            dropTargetTabID = targetTabID
            return
        }

        dropTargetTabID = targetTabID
        withAnimation(Motion.spring) {
            browser.reorderTab(draggedID, to: destination)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if dropTargetTabID == targetTabID {
            dropTargetTabID = nil
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggedTabID = nil
        dropTargetTabID = nil
        return true
    }
}

