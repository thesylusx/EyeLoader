import Foundation
import AVFoundation
import MediaPlayer
import Combine
import UIKit

/// Player extras for one player session: lock screen / Control Center / headset controls (Now Playing) and
/// "continue where you stopped". It only watches and drives `MediaPlayerModel`; the model owns it.
final class PlayerExtras {
    private weak var model: MediaPlayerModel?
    private let key: String
    private let title: String

    private var cancellables = Set<AnyCancellable>()
    private var targets: [(MPRemoteCommand, Any)] = []
    private var observers: [NSObjectProtocol] = []
    private var restored = false
    private var closed = false
    /// While a restore seek is settling the player still reports ~0 s, which must not overwrite the saved position.
    private var holdSavesUntil = Date.distantPast

    init(model: MediaPlayerModel, url: URL) {
        self.model = model
        key = url.lastPathComponent
        title = url.deletingPathExtension().lastPathComponent
        bind(to: model)
        registerRemoteCommands()
        observeSystem(model)
    }

    deinit { shutdown() }

    /// Saves the position and removes the lock screen entry and the remote commands. Safe to call twice.
    func shutdown() {
        guard !closed else { return }
        if let model { savePosition(model.current) }
        closed = true
        cancellables.removeAll()
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers = []
        for (command, token) in targets { command.removeTarget(token) }
        targets = []
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }

    // MARK: Model bindings

    private func bind(to model: MediaPlayerModel) {
        model.$duration
            .receive(on: DispatchQueue.main)
            .sink { [weak self] duration in
                self?.restoreIfNeeded(duration: duration)
                self?.refreshNowPlaying()
            }
            .store(in: &cancellables)

        model.$isPlaying
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playing in
                guard let self else { return }
                self.refreshNowPlaying()
                if !playing, let model = self.model { self.savePosition(model.current) }
            }
            .store(in: &cancellables)

        model.$rate
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlaying() }
            .store(in: &cancellables)

        model.$hasVideo
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlaying() }
            .store(in: &cancellables)

        // While playing the position is stored every few seconds (also covers a force quit).
        model.$current
            .throttle(for: .seconds(5), scheduler: DispatchQueue.main, latest: true)
            .sink { [weak self] value in self?.savePosition(value) }
            .store(in: &cancellables)
    }

    private func observeSystem(_ model: MediaPlayerModel) {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            guard let self, let model = self.model else { return }
            self.savePosition(model.current)
        })
        // A seek finished (UI, lock screen or headset): the lock screen needs the new elapsed time.
        observers.append(center.addObserver(forName: AVPlayerItem.timeJumpedNotification,
                                            object: model.player.currentItem, queue: .main) { [weak self] _ in
            self?.refreshNowPlaying()
        })
    }

    // MARK: Continue where you stopped

    private func restoreIfNeeded(duration: Double) {
        guard !restored, duration > 0 else { return }
        restored = true
        if let saved = PlaybackPositionStore.position(for: key, duration: duration) {
            holdSavesUntil = Date().addingTimeInterval(2)
            model?.seek(to: saved)
        }
    }

    private func savePosition(_ position: Double) {
        guard restored, Date() >= holdSavesUntil, let model, model.duration > 0 else { return }
        PlaybackPositionStore.save(position: position, duration: model.duration, for: key)
    }

    // MARK: Lock screen / Control Center

    private func refreshNowPlaying() {
        guard !closed, let model else { return }
        let elapsed = model.player.currentTime().seconds
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: title,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed.isFinite ? max(0, elapsed) : 0,
            MPNowPlayingInfoPropertyPlaybackRate: model.isPlaying ? Double(model.rate) : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: Double(model.rate),
            MPNowPlayingInfoPropertyMediaType: model.hasVideo
                ? MPNowPlayingInfoMediaType.video.rawValue
                : MPNowPlayingInfoMediaType.audio.rawValue
        ]
        if model.duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = model.duration }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = model.isPlaying ? .playing : .paused
    }

    private func registerRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        func add(_ command: MPRemoteCommand, _ action: @escaping (MediaPlayerModel, MPRemoteCommandEvent) -> Void) {
            command.isEnabled = true
            let token = command.addTarget { [weak self] event in
                guard let model = self?.model else { return .commandFailed }
                DispatchQueue.main.async { action(model, event) }
                return .success
            }
            targets.append((command, token))
        }

        add(center.playCommand) { model, _ in model.play() }
        add(center.pauseCommand) { model, _ in model.pause() }
        add(center.togglePlayPauseCommand) { model, _ in model.toggle() }

        center.skipForwardCommand.preferredIntervals = [10]
        center.skipBackwardCommand.preferredIntervals = [10]
        add(center.skipForwardCommand) { model, event in
            model.skip(by: (event as? MPSkipIntervalCommandEvent)?.interval ?? 10)
        }
        add(center.skipBackwardCommand) { model, event in
            model.skip(by: -((event as? MPSkipIntervalCommandEvent)?.interval ?? 10))
        }
        add(center.changePlaybackPositionCommand) { model, event in
            if let event = event as? MPChangePlaybackPositionCommandEvent { model.seek(to: event.positionTime) }
        }

        // One file per player: no track switching, so the lock screen shows the 10 s skip buttons instead.
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
    }
}
