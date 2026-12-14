import Foundation
import Network

/// Auto-resume after a network drop. When the connection comes back, downloads that failed only because of
/// connectivity (no internet / timeout / connection lost / host unreachable) are resumed through the normal
/// `DownloadManager.resume`, which uses the saved resume data. Each item gets at most 5 automatic resumes.
/// Page-click (WebKit) rows and HLS rows are never touched (they cannot be resumed).
final class NetworkAutoResume {
    static let shared = NetworkAutoResume()

    private static let maxAttempts = 5
    /// Failure texts produced by the download engine for connectivity problems.
    private static let connectivityMessages: Set<String> = [
        "No internet connection.",
        "The connection timed out.",
        "The connection was lost.",
        "Could not reach the server."
    ]

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "eyeloader.network-monitor")
    private var started = false
    private var wasOnline = true
    private var attempts: [UUID: Int] = [:]

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            DispatchQueue.main.async { self?.pathChanged(online: online) }
        }
        monitor.start(queue: queue)
    }

    private func pathChanged(online: Bool) {
        let regained = online && !wasOnline
        wasOnline = online
        guard regained else { return }
        // Let the connection settle before restarting transfers.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.resumeFailed()
        }
    }

    private func resumeFailed() {
        let manager = DownloadManager.shared
        var resumed = 0
        for item in manager.items where item.status == .failed && item.isWeb != true {
            guard let message = item.errorMessage, Self.connectivityMessages.contains(message) else { continue }
            let used = attempts[item.id, default: 0]
            guard used < Self.maxAttempts else { continue }
            attempts[item.id] = used + 1
            manager.resume(item.id)
            resumed += 1
        }
        if resumed > 0 {
            manager.showToast("Network is back: resuming \(resumed) download\(resumed == 1 ? "" : "s")")
        }
    }
}
