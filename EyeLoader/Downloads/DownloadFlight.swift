import SwiftUI
import UIKit

// MARK: - Live numbers for the bottom-bar icon

extension DownloadManager {
    /// Items that are running or waiting for a slot.
    var activeCount: Int {
        items.filter { $0.status.isRunning || $0.status == .queued }.count
    }

    /// Combined progress of running items with a known size; nil when nothing reports a size.
    var overallFraction: Double? {
        var got: Int64 = 0
        var total: Int64 = 0
        for item in items where item.status.isRunning && item.totalBytes > 0 {
            got += min(receivedBytes(item), item.totalBytes)
            total += item.totalBytes
        }
        guard total > 0 else { return nil }
        return Double(got) / Double(total)
    }
}

// MARK: - Where the Downloads icon is on screen

struct DownloadIconAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

// MARK: - Coordinator

struct DownloadFlight: Identifiable {
    let id = UUID()
    /// Screen position of the tap that started the download (nil = middle of the screen).
    let from: CGPoint?
}

/// Watches the download list for NEW items and launches the fly-to-downloads animation.
/// A page download that turns out to be empty junk is removed again within a moment, so the animation waits
/// briefly and only runs when the new item is still there.
final class DownloadFlightCoordinator: ObservableObject {
    @Published private(set) var active: [DownloadFlight] = []
    /// Counts landed flights; the bottom-bar icon bumps when it changes.
    @Published private(set) var arrivals = 0

    private var known = Set<UUID>()

    /// Remember the items that already exist so they do not fly at launch.
    func prime(_ ids: [UUID]) {
        known = Set(ids)
    }

    func sync(ids: [UUID], manager: DownloadManager) {
        let current = Set(ids)
        let fresh = current.subtracting(known)
        known = current
        guard !fresh.isEmpty else { return }

        let from = UserGestureClock.shared.recentPoint(within: 8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self, weak manager] in
            guard let self = self, let manager = manager else { return }
            if manager.items.contains(where: { fresh.contains($0.id) }) {
                self.launch(from: from)
            }
        }
    }

    private func launch(from point: CGPoint?) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let flight = DownloadFlight(from: point)
        active.append(flight)
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.flightDuration) { [weak self] in
            self?.arrivals += 1
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Motion.flightDuration + 0.2) { [weak self] in
            self?.active.removeAll { $0.id == flight.id }
        }
    }
}

// MARK: - Overlay (drawn above the whole screen)

struct DownloadFlightLayer: View {
    @ObservedObject var flights: DownloadFlightCoordinator
    /// Downloads icon rect in this layer's own coordinates (nil while the bottom bar is hidden).
    let target: CGRect?
    /// This layer's frame in screen coordinates.
    let frame: CGRect

    var body: some View {
        ZStack {
            if let target = target {
                ForEach(flights.active) { flight in
                    DownloadFlyer(
                        start: start(for: flight),
                        end: CGPoint(x: target.midX, y: target.midY)
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func start(for flight: DownloadFlight) -> CGPoint {
        if let global = flight.from {
            return CGPoint(x: global.x - frame.minX, y: global.y - frame.minY)
        }
        return CGPoint(x: frame.width / 2, y: frame.height * 0.45)
    }
}

/// Small purple disc that curves from the tap to the Downloads icon, shrinking on the way.
private struct DownloadFlyer: View {
    let start: CGPoint
    let end: CGPoint

    @State private var landed = false

    var body: some View {
        ZStack {
            Circle().fill(Theme.accent)
            Image(systemName: "arrow.down")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
        }
        .frame(width: 38, height: 38)
        .shadow(color: Theme.accent.opacity(0.45), radius: 8, x: 0, y: 3)
        .scaleEffect(landed ? 0.35 : 1)
        .opacity(landed ? 0.2 : 1)
        .animation(.easeIn(duration: Motion.flightDuration), value: landed)
        .position(start)
        // x eases out, y eases in: the path bends like a thrown ball.
        .offset(x: landed ? end.x - start.x : 0)
        .animation(.easeOut(duration: Motion.flightDuration), value: landed)
        .offset(y: landed ? end.y - start.y : 0)
        .animation(.easeIn(duration: Motion.flightDuration), value: landed)
        .allowsHitTesting(false)
        .onAppear {
            DispatchQueue.main.async { landed = true }
        }
    }
}

// MARK: - Bottom-bar button

/// Downloads button: plain icon when idle; progress ring + count badge while downloads run.
struct DownloadsBarButton: View {
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var flights: DownloadFlightCoordinator

    let action: () -> Void
    @State private var bump = false

    var body: some View {
        let count = downloads.activeCount
        Button(action: action) {
            icon(count: count)
                .scaleEffect(bump ? 1.2 : 1)
                .animation(Motion.spring, value: bump)
                .frame(maxWidth: .infinity, minHeight: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(count > 0 ? "Downloads, \(count) active" : "Downloads")
        .onChange(of: flights.arrivals) { _ in
            bump = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { bump = false }
        }
    }

    @ViewBuilder
    private func icon(count: Int) -> some View {
        ZStack {
            if count > 0 {
                Circle()
                    .stroke(Theme.accent.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.04, downloads.overallFraction ?? 0.04)))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Motion.standard, value: downloads.overallFraction)
                Image(systemName: "arrow.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Theme.accent)
            } else {
                Image(systemName: "arrow.down.circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundColor(Theme.textPrimary)
            }
        }
        .frame(width: 26, height: 26)
        .anchorPreference(key: DownloadIconAnchorKey.self, value: .bounds) { $0 }
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Theme.accent))
                    .offset(x: 11, y: -8)
            }
        }
    }
}
