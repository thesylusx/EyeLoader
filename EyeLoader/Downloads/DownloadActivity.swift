import SwiftUI
import UIKit
import Combine
import UserNotifications

// MARK: - Local notifications

/// Posts a local notification when a download finishes or fails while EyeLoader is not on screen.
///
/// It only WATCHES `DownloadManager.items` (status changes), so the download engine itself is untouched and every
/// kind of download (own engine, page-click, HLS) is covered. No widget extension, no entitlements: local
/// notifications work in the unsigned IPA. In the foreground the top banner and the live strip are used instead.
final class DownloadNotifier {
    static let shared = DownloadNotifier()
    static let enabledKey = "eyeloader.notifyDownloads"

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private var cancellable: AnyCancellable?
    private var lastStatus: [UUID: DownloadStatus] = [:]

    private init() { }

    /// Call once at launch (AppDelegate), also when iOS relaunches the app in the background.
    func start() {
        guard cancellable == nil else { return }
        for item in DownloadManager.shared.items { lastStatus[item.id] = item.status }
        cancellable = DownloadManager.shared.$items
            .receive(on: DispatchQueue.main)
            .sink { [weak self] items in self?.handle(items) }
    }

    /// Asks iOS for permission the first time it is needed (first download / toggle switched on).
    func requestAuthorizationIfNeeded() {
        guard Self.isEnabled else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    private func handle(_ items: [DownloadItem]) {
        var seen = Set<UUID>()
        for item in items {
            seen.insert(item.id)
            let previous = lastStatus[item.id]
            lastStatus[item.id] = item.status
            if previous == item.status { continue }

            guard let before = previous else {
                // A brand new item: this is the moment to ask for permission once.
                if item.status.isRunning || item.status == .queued { requestAuthorizationIfNeeded() }
                continue
            }
            let wasActive = before == .queued || before == .probing || before == .downloading || before == .merging
            guard wasActive else { continue }

            if item.status == .completed {
                let name = item.savedFileName ?? item.fileName
                post(title: "Download finished",
                     body: name + " \u{2022} " + DownloadFormat.bytes(item.savedBytes),
                     id: item.id)
            } else if item.status == .failed {
                let message = item.errorMessage ?? ""
                // A download the user cancelled himself is not worth a notification.
                if message.hasPrefix("Cancelled") { continue }
                post(title: "Download failed",
                     body: message.isEmpty ? item.fileName : item.fileName + "\n" + message,
                     id: item.id)
            }
        }
        lastStatus = lastStatus.filter { seen.contains($0.key) }
    }

    private func post(title: String, body: String, id: UUID) {
        guard Self.isEnabled else { return }
        // Foreground: the in-app toast already tells the story.
        if UIApplication.shared.applicationState == .active { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.threadIdentifier = "eyeloader.downloads"
            let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: nil)
            center.add(request)
        }
    }
}

/// Settings > Downloads > Notifications section.
struct DownloadNotificationsSection: View {
    @AppStorage(DownloadNotifier.enabledKey) private var enabled: Bool = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var status: UNAuthorizationStatus = .notDetermined

    var body: some View {
        Section {
            Toggle("Notify when a download finishes or fails", isOn: $enabled)
            if enabled && status == .denied {
                Button("Allow Notifications in iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        } header: {
            Text("Notifications")
        } footer: {
            if enabled && status == .denied {
                Text("Notifications are blocked for EyeLoader in iOS Settings, so nothing can be shown until you allow them there.")
            } else {
                Text("A notification appears when a download finishes or fails while EyeLoader is not on screen. Inside the app, the top banner and the live strip above the bottom bar are used. iOS asks for permission the first time a download starts.")
            }
        }
        .onAppear { refresh() }
        .onChange(of: enabled) { isOn in
            if isOn { DownloadNotifier.shared.requestAuthorizationIfNeeded() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { refresh() }
        }
        .onChange(of: scenePhase) { _ in refresh() }
    }

    private func refresh() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async { status = settings.authorizationStatus }
        }
    }
}

// MARK: - Live progress / speed / ETA

/// Combined live numbers of every running download, refreshed once a second.
/// Speed is smoothed once per item (`itemSpeeds`); the combined speed is the sum of those, so the live strip and the
/// Downloads rows always agree. ETA is only shown when every running download knows its size.
final class DownloadStats: ObservableObject {
    static let shared = DownloadStats()

    /// Queued + checking + downloading + finishing items.
    @Published private(set) var activeCount = 0
    /// Bytes per second over all downloading items (0 = unknown / idle).
    @Published private(set) var speed: Double = 0
    /// Smoothed bytes per second of each downloading item (shared by the Downloads rows).
    @Published private(set) var itemSpeeds: [UUID: Double] = [:]
    /// Seconds left for all running downloads, nil when unknown.
    @Published private(set) var eta: Double?
    /// Combined progress 0...1 over the downloads with a known size, nil when unknown.
    @Published private(set) var fraction: Double?
    /// Text shown instead of a speed when nothing is transferring yet ("Starting..." / "Finishing...").
    @Published private(set) var hint: String = ""

    private var previous: [UUID: Int64] = [:]
    private var lastTick = Date()

    private init() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
    }

    private func tick() {
        let manager = DownloadManager.shared
        let items = manager.items
        let count = items.filter { $0.status.isRunning || $0.status == .queued }.count
        let downloading = items.filter { $0.status == .downloading }
        let merging = items.contains { $0.status == .merging }

        let now = Date()
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now

        var current: [UUID: Int64] = [:]
        var speeds: [UUID: Double] = [:]
        var gotKnown: Int64 = 0
        var sizeKnown: Int64 = 0
        var remaining: Int64 = 0
        var allKnown = true
        for item in downloading {
            let got = manager.receivedBytes(item)
            current[item.id] = got
            let last = itemSpeeds[item.id] ?? 0
            if let before = previous[item.id], dt > 0 {
                let instant = Double(max(0, got - before)) / dt
                var smooth = last == 0 ? instant : last * 0.7 + instant * 0.3
                if smooth < 1 { smooth = 0 }
                speeds[item.id] = smooth
            } else {
                speeds[item.id] = last
            }
            if item.totalBytes > 0 {
                gotKnown += min(got, item.totalBytes)
                sizeKnown += item.totalBytes
                remaining += max(0, item.totalBytes - got)
            } else {
                allKnown = false
            }
        }
        previous = current

        let newSpeed = speeds.values.reduce(0, +)
        let newETA: Double? = (!downloading.isEmpty && allKnown && newSpeed > 1) ? Double(remaining) / newSpeed : nil
        let newFraction: Double? = sizeKnown > 0 ? min(1, Double(gotKnown) / Double(sizeKnown)) : nil
        let newHint: String
        if !downloading.isEmpty { newHint = "" } else if merging { newHint = "Finishing\u{2026}" } else { newHint = "Starting\u{2026}" }

        if activeCount != count { activeCount = count }
        if itemSpeeds != speeds { itemSpeeds = speeds }
        if speed != newSpeed { speed = newSpeed }
        if eta != newETA { eta = newETA }
        if fraction != newFraction { fraction = newFraction }
        if hint != newHint { hint = newHint }
    }

    static func duration(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(max(1, s))s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }
}

/// Small capsule above the bottom bar while something downloads: count, percent, speed, time left, thin progress line.
/// Tap opens the Downloads list.
struct DownloadLiveStrip: View {
    @ObservedObject private var stats = DownloadStats.shared
    let action: () -> Void

    var body: some View {
        ZStack {
            if stats.activeCount > 0 {
                Button(action: action) { content }
                    .buttonStyle(.plain)
                    .accessibilityLabel(label)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.standard, value: stats.activeCount > 0)
    }

    private var content: some View {
        HStack(spacing: 7) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14))
                .foregroundColor(Theme.accent)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 14)
        .frame(height: 30)
        .background(Capsule().fill(Theme.surface))
        .overlay(alignment: .bottomLeading) { progressLine }
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Theme.surfaceStroke, lineWidth: 1))
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var progressLine: some View {
        if let value = stats.fraction {
            GeometryReader { geo in
                Rectangle()
                    .fill(Theme.accent)
                    .frame(width: geo.size.width * CGFloat(value), height: 2)
                    .animation(Motion.standard, value: value)
            }
            .frame(height: 2)
        }
    }

    private var label: String {
        var parts = [stats.activeCount == 1 ? "1 download" : "\(stats.activeCount) downloads"]
        if let value = stats.fraction { parts.append("\(Int((value * 100).rounded()))%") }
        if stats.speed > 1 {
            parts.append(DownloadFormat.bytes(Int64(stats.speed)) + "/s")
            if let eta = stats.eta { parts.append(DownloadStats.duration(eta) + " left") }
        } else if !stats.hint.isEmpty {
            parts.append(stats.hint)
        }
        return parts.joined(separator: " \u{2022} ")
    }
}
