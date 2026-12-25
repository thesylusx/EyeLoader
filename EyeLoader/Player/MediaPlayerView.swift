import SwiftUI
import AVFoundation
import AVKit
import UniformTypeIdentifiers

/// Which downloaded files open in the custom player (only non-media files use Quick Look).
enum MediaKind {
    private static let playable: Set<String> = [
        "mp4", "m4v", "mov", "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"
    ]

    /// AVPlayer support is codec/container dependent. Only advertise the formats this player explicitly supports;
    /// other downloaded files stay available in Files / Quick Look instead of opening a guaranteed-failure screen.
    static func isPlayable(_ url: URL) -> Bool {
        playable.contains(url.pathExtension.lowercased())
    }
}

// MARK: - Model

final class MediaPlayerModel: ObservableObject {
    private static let audioSessionQueue = DispatchQueue(label: "com.novasurf.player-audio-session")

    let player: AVPlayer
    private var item: AVPlayerItem
    private let sourceURL: URL
    private let headers: [String: String]

    @Published var isPlaying = false
    /// Waiting for data (start, seek or stall): the screen shows a spinner.
    @Published var isBuffering = false
    @Published var current: Double = 0
    @Published var duration: Double = 0
    @Published var rate: Float = 1.0
    @Published var failed = false
    @Published var hasVideo = true
    /// The picture is wider than tall (known as soon as the stream reports its size).
    @Published var isLandscapeVideo = false

    var isScrubbing = false
    /// Seeks in flight: the clock does not jump back to the old time while one is running.
    private var seeking = 0
    /// The user (not the system) wants playback: decides whether to resume after a call / reload.
    private var wantsToPlay = false
    /// Automatic reloads of a web stream that failed or never started.
    private var retries = 0
    private var loadGeneration = 0
    private var reachedEnd = false
    private var audioCheckScheduled = false
    /// A fullscreen presentation waits for audio-session activation and a ready item before seeking/playing.
    private var presentationGeneration = 0
    private var pendingPresentationPosition: Double?
    private var presentationSessionReady = false
    private var presentationSeekInFlight = false
    private var handoffPreparationGeneration = 0
    private var handoffPreparation: ((Bool) -> Void)?
    private var timeObserver: Any?
    private var playerObservations: [NSKeyValueObservation] = []
    private var itemObservations: [NSKeyValueObservation] = []
    private var itemTokens: [NSObjectProtocol] = []
    private var interruptionObserver: NSObjectProtocol?
    /// Lock screen controls + remembered position (see PlayerExtras.swift).
    private var extras: PlayerExtras?

    private var isStream: Bool { !sourceURL.isFileURL }
    /// Preserves the user's play/pause intent even if the stream enters the failure state before dismissal.
    var shouldResumePlayback: Bool { wantsToPlay }

    /// `headers` (Referer / User-Agent / Cookie) are used for web streams so protected CDNs answer like they do to the
    /// page; `startAt` continues a web video where the page left off.
    init(url: URL, headers: [String: String] = [:], startAt: Double = 0,
         restoresSavedPosition: Bool = true) {
        let first = AVPlayerItem(asset: Self.makeAsset(url: url, headers: headers))
        sourceURL = url
        self.headers = headers
        item = first
        player = AVPlayer(playerItem: first)
        // Start as soon as the first data is there; normal stall handling returns once playback runs (see observePlayer()).
        player.automaticallyWaitsToMinimizeStalling = false
        observePlayer()
        observeItem()
        detectVideo()
        current = max(0, startAt.isFinite ? startAt : 0)
        // Web-stream models are created during prewarm while the webpage is still playing. Do not claim
        // Now Playing or install remote commands until the native player is actually presented.
        if restoresSavedPosition {
            extras = PlayerExtras(model: self, url: url, restoresPosition: true)
        }
        watchLoad()
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        itemTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    private static func makeAsset(url: URL, headers: [String: String]) -> AVURLAsset {
        headers.isEmpty
            ? AVURLAsset(url: url)
            : AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
    }

    private func configureAudioSession(completion: (() -> Void)? = nil) {
        // A serial queue preserves activation/deactivation order across rapid close/reopen transitions.
        Self.audioSessionQueue.async {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .moviePlayback)
            try? session.setActive(true)
            if let completion {
                DispatchQueue.main.async { completion() }
            }
        }
    }

    private func deactivateAudioSession() {
        Self.audioSessionQueue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// Reuses this exact AVPlayer/AVPlayerItem for a new fullscreen presentation.
    func matches(url: URL, headers: [String: String]) -> Bool {
        !failed && item.status != .failed && sourceURL == url && self.headers == headers
    }

    /// Called when the retained web player is presented again. Page time always wins, including 0 seconds.
    func resumeForPresentation(at position: Double, autoplay: Bool = true) {
        presentationGeneration += 1
        let generation = presentationGeneration
        let target = max(0, position.isFinite ? position : current)
        pendingPresentationPosition = target
        presentationSessionReady = false
        presentationSeekInFlight = false
        wantsToPlay = autoplay
        isBuffering = true
        reachedEnd = false

        if extras == nil {
            extras = PlayerExtras(model: self, url: sourceURL, restoresPosition: false)
        }

        configureAudioSession { [weak self] in
            guard let self, self.presentationGeneration == generation,
                  self.pendingPresentationPosition != nil else { return }
            self.presentationSessionReady = true
            self.beginPendingPresentationIfReady(generation: generation)
        }
        // stop() invalidates the previous timeout; restart it for a retained item that is still loading.
        watchLoad()
    }

    private func beginPendingPresentationIfReady(generation: Int) {
        guard generation == presentationGeneration,
              presentationSessionReady, !presentationSeekInFlight,
              let target = pendingPresentationPosition,
              !failed, item.status == .readyToPlay else { return }

        let now = player.currentTime().seconds
        let currentTime = now.isFinite ? max(0, now) : current

        guard abs(currentTime - target) > 0.25 else {
            pendingPresentationPosition = nil
            presentationSessionReady = false
            current = target
            if wantsToPlay {
                startPresentationPlayback(generation: generation)
            } else {
                player.pause()
                isBuffering = false
            }
            return
        }

        let boundedTarget = duration > 0 ? min(target, duration) : target
        current = boundedTarget
        presentationSeekInFlight = true
        let tolerance = isStream ? CMTime(seconds: 1, preferredTimescale: 600) : .zero
        let seekingItem = item
        runSeek(to: boundedTarget, tolerance: tolerance) { [weak self] finished in
            guard let self, self.presentationGeneration == generation else { return }
            self.presentationSeekInFlight = false
            guard !self.failed else { return }
            if finished {
                self.current = boundedTarget
                self.pendingPresentationPosition = nil
                self.presentationSessionReady = false
                if self.wantsToPlay {
                    self.startPresentationPlayback(generation: generation)
                } else {
                    self.player.pause()
                    self.isBuffering = false
                }
            } else if self.item === seekingItem, self.item.status == .readyToPlay {
                // A user seek may supersede this seek on the same item; follow the settled player clock.
                let actual = self.player.currentTime().seconds
                if actual.isFinite { self.current = max(0, actual) }
                self.pendingPresentationPosition = nil
                self.presentationSessionReady = false
                if self.wantsToPlay {
                    self.startPresentationPlayback(generation: generation)
                } else {
                    self.player.pause()
                    self.isBuffering = false
                }
            } else {
                // The item was replaced during the seek. Keep the page position pending until the new item is ready.
                self.presentationSessionReady = true
                self.beginPendingPresentationIfReady(generation: generation)
            }
        }
    }

    private func startPresentationPlayback(generation: Int) {
        guard generation == presentationGeneration, wantsToPlay, !failed else { return }
        isBuffering = true
        player.defaultRate = rate
        player.play()
    }

    /// Player-level state: play / buffering status, the clock and phone-call interruptions. Lives as long as the model.
    private func observePlayer() {
        playerObservations.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            DispatchQueue.main.async {
                guard let self else { return }
                if status == .playing, !player.automaticallyWaitsToMinimizeStalling {
                    player.automaticallyWaitsToMinimizeStalling = true
                }
                self.isPlaying = status != .paused
                self.isBuffering = status == .waitingToPlayAtSpecifiedRate
                    || self.pendingPresentationPosition != nil
                    || self.presentationSeekInFlight
            }
        })

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self, !self.isScrubbing, self.seeking == 0 else { return }
            let seconds = time.seconds
            self.current = seconds.isFinite ? max(0, seconds) : 0
        }

        // A call / Siri / another app pauses the player: continue when the system says it may.
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended,
                  let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                  AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume),
                  self.wantsToPlay else { return }
            self.play()
        }
    }

    /// Item-level state. Rebuilt whenever the item is replaced (see `reload`).
    private func observeItem() {
        let watched = item
        itemObservations = [
            watched.observe(\.status, options: [.new]) { [weak self] observed, _ in
                DispatchQueue.main.async {
                    guard let self, observed === self.item else { return }
                    if observed.status == .failed {
                        self.handleFailure()
                        // Keep prewarming through the model's silent retry; fail only after retries are exhausted.
                        if self.failed { self.finishHandoffPreparation(false) }
                    }
                    self.updateDuration(observed.duration)
                    if observed.status == .readyToPlay {
                        self.finishHandoffPreparation(true)
                        self.confirmAudioOnlyLater()
                        self.beginPendingPresentationIfReady(generation: self.presentationGeneration)
                    }
                }
            },
            watched.observe(\.duration, options: [.new]) { [weak self] observed, _ in
                DispatchQueue.main.async {
                    guard let self, observed === self.item else { return }
                    self.updateDuration(observed.duration)
                }
            },
            // A picture size means there is video, whatever the track probe said first (streams report tracks late).
            watched.observe(\.presentationSize, options: [.new]) { [weak self] observed, _ in
                guard observed.presentationSize.width > 0 else { return }
                let wide = observed.presentationSize.width > observed.presentationSize.height
                DispatchQueue.main.async {
                    guard let self, observed === self.item else { return }
                    self.hasVideo = true
                    if self.isLandscapeVideo != wide { self.isLandscapeVideo = wide }
                }
            }
        ]

        let center = NotificationCenter.default
        itemTokens = [
            center.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: watched, queue: .main) { [weak self] _ in
                self?.reachedEnd = true
                self?.wantsToPlay = false
            },
            // The stream broke in the middle of playback (connection lost, expired segment).
            center.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: watched, queue: .main) { [weak self] _ in
                self?.handleFailure()
            }
        ]
    }

    private func stopObservingItem() {
        itemObservations.removeAll()
        itemTokens.forEach { NotificationCenter.default.removeObserver($0) }
        itemTokens.removeAll()
    }

    private func updateDuration(_ time: CMTime) {
        let seconds = time.seconds
        if seconds.isFinite, seconds > 0 { duration = seconds }
    }

    // MARK: Reliability

    /// Web streams get two silent reloads from the last position before the failure screen shows. Files fail at once.
    private func handleFailure() {
        guard !failed else { return }
        if isStream, retries < 2 {
            reload()
        } else {
            failed = true
        }
    }

    /// Builds a fresh item for the same address and continues where playback stopped.
    private func reload() {
        retries += 1
        let resumeAt = current
        stopObservingItem()
        let fresh = AVPlayerItem(asset: Self.makeAsset(url: sourceURL, headers: headers))
        item = fresh
        audioCheckScheduled = false
        reachedEnd = false
        player.automaticallyWaitsToMinimizeStalling = false
        player.replaceCurrentItem(with: fresh)
        observeItem()
        if resumeAt > 1 { seekLoose(to: resumeAt) }
        if wantsToPlay, pendingPresentationPosition == nil {
            player.defaultRate = rate
            player.play()
        }
        watchLoad()
    }

    /// Loads the native item while the webpage keeps playing. The caller pauses the page only after this succeeds.
    func prepareForHandoff(timeout: TimeInterval = 16, completion: @escaping (Bool) -> Void) {
        if item.status == .readyToPlay { completion(true); return }
        if item.status == .failed || failed { completion(false); return }

        handoffPreparationGeneration += 1
        let generation = handoffPreparationGeneration
        handoffPreparation = completion
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { [weak self] in
            guard let self, self.handoffPreparationGeneration == generation,
                  self.handoffPreparation != nil else { return }
            self.finishHandoffPreparation(false)
        }
    }

    private func finishHandoffPreparation(_ ready: Bool) {
        guard let completion = handoffPreparation else { return }
        handoffPreparation = nil
        handoffPreparationGeneration += 1
        completion(ready)
    }

    /// Failure screen > Retry.
    func retry() {
        retries = 0
        failed = false
        wantsToPlay = true
        reload()
    }

    /// A stream that is still not ready after 20 s counts as failed (dead link, blocked request): reload, then give up.
    private func watchLoad() {
        guard isStream else { return }
        loadGeneration += 1
        let generation = loadGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self, generation == self.loadGeneration, !self.failed,
                  self.item.status != .readyToPlay else { return }
            self.handleFailure()
        }
    }

    /// Local files only: the track probe decides at once. Web streams are never probed separately (it only repeated
    /// the playlist / header requests the player already makes): they start with the picture on, a picture size
    /// confirms it, and `confirmAudioOnlyLater` switches it off for audio-only streams.
    private func detectVideo() {
        let asset = item.asset
        guard (asset as? AVURLAsset)?.url.isFileURL ?? false else { return }
        Task { [weak self] in
            let tracks = try? await asset.loadTracks(withMediaType: .video)
            let found = !(tracks?.isEmpty ?? true)
            await MainActor.run {
                self?.hasVideo = found
            }
        }
    }

    /// Stream is ready but still shows no picture size and no video track after a short wait: audio only.
    private func confirmAudioOnlyLater() {
        guard !audioCheckScheduled else { return }
        audioCheckScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.item.presentationSize == .zero else { return }
            let hasVideoTrack = self.item.tracks.contains { $0.assetTrack?.mediaType == .video }
            if !hasVideoTrack { self.hasVideo = false }
        }
    }

    // MARK: Controls

    func play() {
        wantsToPlay = true
        // The presentation handoff owns the initial seek; controls/remote commands may request play,
        // but must wait for that seek and session activation to finish.
        if pendingPresentationPosition != nil || presentationSeekInFlight {
            beginPendingPresentationIfReady(generation: presentationGeneration)
            return
        }
        if reachedEnd {
            reachedEnd = false
            seek(to: 0)
        }
        configureAudioSession { [weak self] in
            guard let self, self.wantsToPlay, self.pendingPresentationPosition == nil,
                  !self.presentationSeekInFlight, !self.failed else { return }
            self.player.defaultRate = self.rate
            self.player.play()
        }
    }

    func pause() {
        wantsToPlay = false
        player.pause()
    }

    func toggle() {
        if player.timeControlStatus == .paused { play() } else { pause() }
    }

    func stop(deactivateAudioSession shouldDeactivate: Bool = true) {
        presentationGeneration += 1
        pendingPresentationPosition = nil
        presentationSessionReady = false
        presentationSeekInFlight = false
        finishHandoffPreparation(false)
        wantsToPlay = false
        isBuffering = false
        loadGeneration += 1

        let seconds = player.currentTime().seconds
        if seconds.isFinite { current = max(0, seconds) }

        // Save the final position and unregister lock-screen/remote-command observers.
        extras?.shutdown()
        extras = nil
        player.pause()

        if shouldDeactivate { deactivateAudioSession() }
    }

    func setRate(_ value: Float) {
        rate = value
        player.defaultRate = value
        if player.timeControlStatus != .paused { player.rate = value }
    }

    /// Seek that lands on the nearest keyframe: instant on streams, no decoding up to the exact frame.
    private func seekLoose(to seconds: Double) {
        let tolerance = CMTime(seconds: 1.5, preferredTimescale: 600)
        runSeek(to: seconds, tolerance: tolerance)
    }

    private func runSeek(to seconds: Double, tolerance: CMTime, completion: ((Bool) -> Void)? = nil) {
        seeking += 1
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600),
                    toleranceBefore: tolerance, toleranceAfter: tolerance) { [weak self] finished in
            DispatchQueue.main.async {
                guard let self else { return }
                self.seeking = max(0, self.seeking - 1)
                completion?(finished)
            }
        }
    }

    func seek(to seconds: Double) {
        let upper = duration > 0 ? duration : seconds
        let target = min(max(0, seconds), upper)
        reachedEnd = false
        current = target
        // Local files land on the exact frame; streams on the nearest keyframe (exact seeks make them re-buffer).
        runSeek(to: target, tolerance: isStream ? CMTime(seconds: 1, preferredTimescale: 600) : .zero)
    }

    func skip(by delta: Double) {
        seek(to: current + delta)
    }

    func beginScrub() {
        isScrubbing = true
    }

    func endScrub() {
        seek(to: current)
        isScrubbing = false
    }
}

// MARK: - Video surface

final class PlayerLayerView: UIView, AVPictureInPictureControllerDelegate {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    private(set) var pictureInPictureController: AVPictureInPictureController?
    private var pictureInPicturePossibleObservation: NSKeyValueObservation?
    private var firstFrameObservation: NSKeyValueObservation?
    var onPictureInPictureStateChange: ((Bool, Bool, Bool) -> Void)?
    var onFirstFrameReadyChange: ((Bool) -> Void)?
    var isPictureInPictureActive: Bool { pictureInPictureController?.isPictureInPictureActive ?? false }

    func observeFirstFrameReadiness() {
        guard firstFrameObservation == nil else { return }
        firstFrameObservation = playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] layer, _ in
            DispatchQueue.main.async {
                self?.onFirstFrameReadyChange?(layer.isReadyForDisplay)
            }
        }
    }

    func configurePictureInPicture() {
        guard BrowserSettings.pictureInPicture,
              AVPictureInPictureController.isPictureInPictureSupported() else {
            onPictureInPictureStateChange?(false, false, false)
            return
        }
        if pictureInPictureController == nil {
            pictureInPictureController = AVPictureInPictureController(playerLayer: playerLayer)
            pictureInPictureController?.delegate = self
            pictureInPictureController?.canStartPictureInPictureAutomaticallyFromInline = true
            pictureInPicturePossibleObservation = pictureInPictureController?.observe(
                \.isPictureInPicturePossible, options: [.initial, .new]
            ) { [weak self] controller, _ in
                DispatchQueue.main.async {
                    self?.onPictureInPictureStateChange?(true, controller.isPictureInPictureActive,
                                                         controller.isPictureInPicturePossible)
                }
            }
        }
        let controller = pictureInPictureController
        onPictureInPictureStateChange?(true, controller?.isPictureInPictureActive ?? false,
                                       controller?.isPictureInPicturePossible ?? false)
    }

    func startPictureInPicture() {
        configurePictureInPicture()
        guard let controller = pictureInPictureController, controller.isPictureInPicturePossible else { return }
        controller.startPictureInPicture()
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        onPictureInPictureStateChange?(true, true, true)
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        onPictureInPictureStateChange?(true, false, pictureInPictureController.isPictureInPicturePossible)
    }

    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        onPictureInPictureStateChange?(true, false, pictureInPictureController.isPictureInPicturePossible)
    }

    private var foregroundObserver: NSObjectProtocol?
    private var attachedBefore = false

    /// Re-binds the player to the layer. A layer that lost its video output keeps the audio running while the
    /// screen stays black; binding again when the view re-enters the window (or the app returns) restores the picture.
    private func rebind() {
        // PiP owns this layer while active; rebinding it can interrupt the system presentation.
        guard !isPictureInPictureActive, let player = playerLayer.player else { return }
        playerLayer.player = nil
        playerLayer.player = player
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            // The first attach needs no re-bind (the layer already holds the player); doing it there blanked the
            // picture for a moment right when the player opened.
            if attachedBefore { rebind() }
            attachedBefore = true
            configurePictureInPicture()
            if foregroundObserver == nil {
                foregroundObserver = NotificationCenter.default.addObserver(
                    forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
                ) { [weak self] _ in self?.rebind() }
            }
        } else if let token = foregroundObserver {
            NotificationCenter.default.removeObserver(token)
            foregroundObserver = nil
        }
    }

    deinit {
        if let token = foregroundObserver { NotificationCenter.default.removeObserver(token) }
    }
}

final class PlayerSurfaceController: ObservableObject {
    @Published private(set) var isPiPAvailable = false
    @Published private(set) var isPiPActive = false
    @Published private(set) var isPiPPossible = false
    @Published private(set) var isFirstFrameReady = false
    weak var view: PlayerLayerView?

    func attach(_ view: PlayerLayerView) {
        self.view = view
        view.onPictureInPictureStateChange = { [weak self] available, active, possible in
            DispatchQueue.main.async {
                self?.isPiPAvailable = available
                self?.isPiPActive = active
                self?.isPiPPossible = possible
            }
        }
        view.onFirstFrameReadyChange = { [weak self] ready in
            DispatchQueue.main.async { self?.isFirstFrameReady = ready }
        }
        view.observeFirstFrameReadiness()
        view.configurePictureInPicture()
    }

    func startPictureInPicture() { view?.startPictureInPicture() }
}

private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    let gravity: AVLayerVideoGravity
    let controller: PlayerSurfaceController

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = gravity
        controller.attach(view)
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.videoGravity = gravity
        controller.attach(view)
    }
}

// MARK: - Player screen

struct MediaPlayerView: View {
    let url: URL
    /// nil = restore a local file's saved position; a value (including 0) = explicit page/request position.
    private let startAt: Double?
    /// Shown instead of the file name (web videos use the page title).
    private let customTitle: String?
    /// Web videos: lets the download button list / save the qualities of the video being played (nil = no button).
    private let downloadSource: PlayerDownloadSource?
    /// The page's play/pause state at the moment it was handed off.
    private let autoplay: Bool
    /// Called once when the player goes away with the last position and whether it was playing
    /// (web videos use it to continue the page's own video at the same time).
    private let onClose: ((Double, Bool) -> Void)?
    /// Web-stream models are retained by BrowserTab across fullscreen dismissal.
    private let retainsModelForReuse: Bool

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: MediaPlayerModel
    @StateObject private var volume = SystemVolume()
    @StateObject private var surfaceController = PlayerSurfaceController()
    /// External subtitle file (.srt / .vtt) loaded by the user (see PlayerSubtitles.swift).
    @StateObject private var subtitles = NovaSubtitleController()

    @State private var controlsVisible = true
    @State private var fillScreen = false
    @State private var hideTask: DispatchWorkItem?

    // Orientation: the player opens in portrait; `isLandscapeUI` mirrors the real screen shape (rotate button state),
    // `entryWasLandscape` remembers how the app looked when the player opened so closing can put it back.
    @State private var isLandscapeUI = false
    @State private var entryWasLandscape: Bool?

    // Player gestures: side-zone vertical = brightness/volume, center horizontal = seek, center downward = close.
    @State private var swipeMode: SwipeMode = .undecided
    @State private var hud: PlayerHUD?
    @State private var hudTask: DispatchWorkItem?
    @State private var dragBase: Float?
    @State private var dragOrigin: CGFloat = 0
    @State private var originalBrightness: CGFloat?
    @State private var brightnessChanged = false
    @State private var dismissOffset: CGFloat = 0
    @State private var isDismissing = false
    @State private var heldPlaybackRate: Float?
    @State private var seekStart: Double?
    @State private var seekPreview: Double?

    // Subtitle import
    @State private var showSubtitleImporter = false
    @State private var subtitleError: String?

    private static let speeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0, 3.5, 4.0]

    /// What the current finger drag does. Decided once per drag from where it started, so a drag never changes role.
    private enum SwipeMode { case undecided, adjust, seek, dismiss, ignored }

    /// Share of the screen width on each side that belongs to brightness (left) / volume (right).
    private static let sideZoneFraction: CGFloat = 0.30
    /// A downward swipe in the center closes the player after this distance (or a short fast flick).
    private static let dismissMinDistance: CGFloat = 120

    /// Picker types for subtitle files: the .srt / .vtt extension types plus plain text. If the system cannot
    /// resolve the extension types, any file can be picked (the extension is checked again after picking).
    private static let subtitleTypes: [UTType] = {
        let known = ["srt", "vtt"].compactMap { UTType(filenameExtension: $0) }
        return known.count == 2 ? known + [.plainText] : [.data]
    }()
    private static let subtitleExtensions: Set<String> = ["srt", "vtt"]

    init(url: URL, title: String? = nil, headers: [String: String] = [:], startAt: Double? = nil,
         model: MediaPlayerModel? = nil, autoplay: Bool = true,
         downloadSource: PlayerDownloadSource? = nil,
         onClose: ((Double, Bool) -> Void)? = nil) {
        self.url = url
        self.startAt = startAt
        self.customTitle = title
        self.downloadSource = downloadSource
        self.autoplay = autoplay
        self.onClose = onClose
        retainsModelForReuse = model != nil
        _model = StateObject(wrappedValue: model ?? MediaPlayerModel(
            url: url, headers: headers, startAt: startAt ?? 0,
            restoresSavedPosition: startAt == nil
        ))
    }

    private var displayTitle: String {
        if let t = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        return url.deletingPathExtension().lastPathComponent
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if model.hasVideo {
                PlayerSurface(player: model.player, gravity: fillScreen ? .resizeAspectFill : .resizeAspect,
                              controller: surfaceController)
                    .ignoresSafeArea()
            } else {
                audioArtwork
            }

            tapLayer

            // Keep the first fullscreen frame from appearing as an unexplained black screen.
            if model.hasVideo, !surfaceController.isFirstFrameReady, !model.failed {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.5)
                    .allowsHitTesting(false)
            }

            if let seekPreview, model.duration > 0 {
                Label("\(Self.clock(seekPreview)) / \(Self.clock(model.duration))",
                      systemImage: "arrow.left.and.right")
                    .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .allowsHitTesting(false)
            }

            // External subtitles: above the picture, below the controls, never takes touches. Video only.
            if model.hasVideo, !model.failed {
                NovaSubtitleOverlay(controller: subtitles,
                                    bottomPadding: controlsVisible ? 108 : 24)
            }

            // With the controls shown the spinner sits inside the play button instead.
            if model.isBuffering, !controlsVisible, !model.failed {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                    .scaleEffect(1.5)
                    .allowsHitTesting(false)
            }

            if model.failed {
                failureView
            } else if controlsVisible {
                controls
                    .transition(.opacity)
            }

            if let hud {
                PlayerHUDView(hud: hud)
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: hud.kind == .brightness ? .leading : .trailing)
                    .padding(.horizontal, 28)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            VolumeHost(volume: volume)
                .frame(width: 1, height: 1)
                .allowsHitTesting(false)
        }
        // Swipe-down to exit moves the whole player; the static black behind it keeps the sides clean while it slides.
        .offset(y: dismissOffset)
        .background(Color.black.ignoresSafeArea())
        // Follows the real screen shape (also when the phone is turned by hand) without touching the layout.
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { isLandscapeUI = proxy.size.width > proxy.size.height }
                    .onChange(of: proxy.size) { size in isLandscapeUI = size.width > size.height }
            }
        )
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
        .onAppear {
            originalBrightness = playerScreen.brightness
            applyPortraitFirst()
            if retainsModelForReuse || startAt != nil {
                model.resumeForPresentation(at: startAt ?? 0, autoplay: autoplay)
            } else {
                model.play()
            }
            scheduleHide()
            subtitles.update(time: model.current)
        }
        .onDisappear {
            hideTask?.cancel()
            hudTask?.cancel()
            // Report the last position before the player goes quiet (page video continues from here).
            let seconds = model.player.currentTime().seconds
            let last = seconds.isFinite ? max(0, seconds) : model.current
            onClose?(last, model.shouldResumePlayback)
            model.stop(deactivateAudioSession: !retainsModelForReuse)
            if brightnessChanged, let originalBrightness { playerScreen.brightness = originalBrightness }
            restoreOrientation()
            subtitles.clear()
        }
        .onChange(of: model.isPlaying) { playing in
            if playing {
                scheduleHide()
            } else {
                hideTask?.cancel()
                withAnimation(Motion.standard) { controlsVisible = true }
            }
        }
        .onChange(of: model.current) { time in
            subtitles.update(time: time)
        }
        .fileImporter(isPresented: $showSubtitleImporter,
                      allowedContentTypes: Self.subtitleTypes,
                      allowsMultipleSelection: false) { result in
            handleSubtitleImport(result)
        }
        .alert("Subtitles can't be loaded", isPresented: subtitleAlertBinding) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(subtitleError ?? "")
        }
    }

    // MARK: Pieces

    /// Audio-only: soft accent glow, a glass disc with the waveform, title and play state.
    private var audioArtwork: some View {
        ZStack {
            RadialGradient(colors: [Theme.accent.opacity(0.35), Color.black],
                           center: .center, startRadius: 20, endRadius: 420)
                .ignoresSafeArea()

            VStack(spacing: 26) {
                ZStack {
                    Circle()
                        .fill(Theme.accentGradient)
                        .opacity(0.22)
                        .frame(width: 196, height: 196)
                    Circle()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                        .frame(width: 196, height: 196)
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 142, height: 142)
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                    Image(systemName: "waveform")
                        .font(.system(size: 54, weight: .light))
                        .foregroundStyle(Theme.accentGradient)
                }
                .shadow(color: Theme.accent.opacity(0.35), radius: 30, x: 0, y: 10)

                VStack(spacing: 6) {
                    Text(displayTitle)
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                    Text(model.isPlaying ? "Playing" : "Paused")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 32)
            }
        }
    }

    /// Tap toggles controls; double-tap skips 10 s; long-press temporarily switches to 2x. Side vertical swipes
    /// adjust brightness/volume, center horizontal swipes seek, and center downward swipes close the player.
    private var tapLayer: some View {
        GeometryReader { geo in
            let halfSize = CGSize(width: geo.size.width / 2, height: geo.size.height)
            HStack(spacing: 0) {
                half(kind: .brightness, size: halfSize, skip: -10)
                half(kind: .volume, size: halfSize, skip: 10)
            }
        }
        .ignoresSafeArea()
    }

    private func half(kind: PlayerHUD.Kind, size: CGSize, skip: Double) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.skip(by: skip); scheduleHide() }
            .onTapGesture { toggleControls() }
            .onLongPressGesture(minimumDuration: 0.35, pressing: { pressing in
                if pressing {
                    if heldPlaybackRate == nil {
                        heldPlaybackRate = model.rate
                        model.setRate(2.0)
                    }
                } else if let previous = heldPlaybackRate {
                    model.setRate(previous)
                    heldPlaybackRate = nil
                    scheduleHide()
                }
            }, perform: {})
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in handleDrag(value, kind: kind, size: size) }
                    .onEnded { value in endDrag(value, size: size) }
            )
    }

    private var failureView: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36))
                .foregroundColor(.white.opacity(0.8))
            Text(url.isFileURL ? "This file can't be played here." : "This video could not be loaded.")
                .font(.system(size: 15))
                .foregroundColor(.white.opacity(0.8))
            HStack(spacing: 12) {
                if !url.isFileURL {
                    Button("Retry") { model.retry() }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                }
                ShareLink(item: url) {
                    Label("Open in another app", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .tint(.white)
                Button("Close") { closePlayer() }
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
        }
    }

    private var controls: some View {
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 190)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack {
                topBar
                Spacer()
                centerButtons
                Spacer()
                bottomBar
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { closePlayer() } label: {
                PlayerGlassIcon(symbol: "chevron.left", size: 42, iconSize: 17)
            }
            .buttonStyle(.novaPress)
            .accessibilityLabel("Close player")

            Text(displayTitle)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 1)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)

            // Web videos: tap = highest quality at once, arrow = pick a quality (smaller file).
            if let source = downloadSource {
                QualityDownloadControl(detector: source.detector,
                                       src: source.src,
                                       duration: source.duration,
                                       tint: .white,
                                       onOpenPicker: { hideTask?.cancel() },
                                       onDone: { scheduleHide() })
                    .padding(.horizontal, 12)
                    .frame(height: 42)
                    .playerPill()
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func skipButton(_ symbol: String, label: String, delta: Double) -> some View {
        Button {
            Haptics.tap()
            model.skip(by: delta)
            scheduleHide()
        } label: {
            PlayerGlassIcon(symbol: symbol, size: 56, iconSize: 24)
        }
        .buttonStyle(.novaPress)
        .accessibilityLabel(label)
    }

    private var centerButtons: some View {
        HStack(spacing: 34) {
            skipButton("gobackward.10", label: "Back 10 seconds", delta: -10)

            Button {
                Haptics.tap()
                model.toggle()
            } label: {
                ZStack {
                    Circle().fill(Theme.accentGradient)
                    Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                    if model.isBuffering {
                        ProgressView().progressViewStyle(.circular).tint(.white).scaleEffect(1.3)
                    } else {
                        Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundColor(.white)
                            // The play triangle looks centered a little to the right of the circle's middle.
                            .offset(x: model.isPlaying ? 0 : 2)
                    }
                }
                .frame(width: 78, height: 78)
                .shadow(color: Theme.accent.opacity(0.45), radius: 20, x: 0, y: 6)
            }
            .buttonStyle(.novaPress)
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")

            skipButton("goforward.10", label: "Forward 10 seconds", delta: 10)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(Self.clock(model.current))
                    .frame(minWidth: 44, alignment: .leading)

                PlayerScrubber(
                    value: Binding(get: { model.current }, set: { model.current = $0 }),
                    range: max(model.duration, 1),
                    format: Self.clock,
                    onBegin: {
                        model.beginScrub()
                        hideTask?.cancel()
                    },
                    onEnd: {
                        model.endScrub()
                        scheduleHide()
                    },
                    onAdjust: { delta in
                        model.skip(by: delta)
                        scheduleHide()
                    }
                )

                Text(Self.clock(model.duration))
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundColor(.white)

            HStack(spacing: 12) {
                Menu {
                    ForEach(Self.speeds, id: \.self) { value in
                        Button {
                            model.setRate(value)
                            scheduleHide()
                        } label: {
                            if model.rate == value {
                                Label(Self.rateLabel(value), systemImage: "checkmark")
                            } else {
                                Text(Self.rateLabel(value))
                            }
                        }
                    }
                } label: {
                    Text(Self.rateLabel(model.rate))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .playerPill()
                }
                .accessibilityLabel("Playback speed")

                if model.hasVideo {
                    subtitleMenu
                    if surfaceController.isPiPAvailable {
                        Button {
                            surfaceController.startPictureInPicture()
                            scheduleHide()
                        } label: {
                            PlayerGlassIcon(symbol: "pip.enter", size: 38, iconSize: 16,
                                            tint: surfaceController.isPiPActive ? Theme.accent : .white)
                        }
                        .buttonStyle(.novaPress)
                        .disabled(!surfaceController.isPiPPossible || surfaceController.isPiPActive)
                        .accessibilityLabel("Picture in Picture")
                    }
                }

                Spacer()

                if model.hasVideo {
                    // The icon shows the orientation a tap switches to; it turns accent-colored while in landscape.
                    Button { toggleOrientation() } label: {
                        PlayerGlassIcon(symbol: orientationSymbol, size: 38, iconSize: 16,
                                        tint: isLandscapeUI ? Theme.accent : .white)
                    }
                    .buttonStyle(.novaPress)
                    .accessibilityLabel(isLandscapeUI ? "Switch to portrait" : "Switch to landscape")
                    .accessibilityValue(isLandscapeUI ? "Landscape" : "Portrait")

                    Button {
                        withAnimation(Motion.standard) { fillScreen.toggle() }
                        scheduleHide()
                    } label: {
                        PlayerGlassIcon(symbol: fillScreen
                                        ? "arrow.down.right.and.arrow.up.left"
                                        : "arrow.up.left.and.arrow.down.right",
                                        size: 38, iconSize: 16)
                    }
                    .buttonStyle(.novaPress)
                    .accessibilityLabel("Fullscreen")
                }
            }
            .foregroundColor(.white)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    // MARK: Behaviour

    /// Closes the player without the cover slide animation (mirrors how it opened), so the page video appears
    /// to continue in place.
    private func closePlayer() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { dismiss() }
    }

    private func toggleControls() {
        withAnimation(Motion.standard) { controlsVisible.toggle() }
        if controlsVisible { scheduleHide() }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard model.isPlaying else { return }
        let work = DispatchWorkItem {
            if model.isScrubbing {
                scheduleHide()
            } else {
                withAnimation(Motion.standard) { controlsVisible = false }
            }
        }
        hideTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    // MARK: Player gestures (brightness / volume / horizontal seek / swipe down to exit)

    private var playerScreen: UIScreen {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen ?? UIScreen.main
    }

    /// Routes one drag by where it started: side zones adjust brightness / volume; center horizontal seeks and downward closes.
    private func handleDrag(_ value: DragGesture.Value, kind: PlayerHUD.Kind, size: CGSize) {
        guard !isDismissing else { return }

        if swipeMode == .undecided {
            // `size` is one half of the screen; the start point is turned into a share of the full width.
            let startX = (kind == .volume ? size.width : 0) + value.startLocation.x
            let fraction = startX / max(size.width * 2, 1)
            if fraction < Self.sideZoneFraction || fraction > 1 - Self.sideZoneFraction {
                swipeMode = .adjust
            } else {
                // Center: horizontal = seek preview; downward vertical = dismiss.
                let t = value.translation
                if abs(t.width) > abs(t.height) {
                    guard model.duration > 0 else { swipeMode = .ignored; return }
                    swipeMode = .seek
                    seekStart = model.current
                    seekPreview = model.current
                } else {
                    swipeMode = t.height > 0 ? .dismiss : .ignored
                }
            }
        }

        switch swipeMode {
        case .adjust:
            adjust(kind, drag: value, height: size.height)
        case .seek:
            guard model.duration > 0, let origin = seekStart else { return }
            let fullWidth = max(size.width * 2, 1)
            let delta = Double(value.translation.width / fullWidth) * model.duration
            seekPreview = min(max(origin + delta, 0), model.duration)
        case .dismiss:
            dismissOffset = max(0, value.translation.height)
        case .undecided, .ignored:
            break
        }
    }

    private func endDrag(_ value: DragGesture.Value, size: CGSize) {
        let completedMode = swipeMode
        let finalSeek = seekPreview
        defer {
            swipeMode = .undecided
            dragBase = nil
            seekStart = nil
            seekPreview = nil
        }

        if completedMode == .seek {
            if let finalSeek {
                model.seek(to: finalSeek)
                scheduleHide()
            }
            return
        }
        guard completedMode == .dismiss, !isDismissing else { return }

        let distance = value.translation.height
        let threshold = max(Self.dismissMinDistance, size.height * 0.15)
        // A short but fast flick also counts; slow, short drags spring back.
        let flick = distance > 60 && value.predictedEndTranslation.height > threshold * 3
        if distance > threshold || flick {
            commitDismiss(height: size.height)
        } else {
            withAnimation(Motion.spring) { dismissOffset = 0 }
        }
    }

    /// Slides the player off the bottom, then closes it through the normal close path (same cleanup as the back button).
    private func commitDismiss(height: CGFloat) {
        isDismissing = true
        hideTask?.cancel()
        let duration = 0.22
        withAnimation(.easeIn(duration: duration)) { dismissOffset = height }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { closePlayer() }
    }

    private func adjust(_ kind: PlayerHUD.Kind, drag: DragGesture.Value, height: CGFloat) {
        let t = drag.translation
        if dragBase == nil {
            // Only a mostly vertical swipe counts; horizontal drags are ignored.
            guard abs(t.height) > abs(t.width) else { return }
            dragBase = kind == .brightness ? Float(playerScreen.brightness) : volume.level
            dragOrigin = t.height
        }
        let delta = Float(-(t.height - dragOrigin) / max(height * 0.55, 1))
        let value = min(max((dragBase ?? 0) + delta, 0), 1)
        switch kind {
        case .brightness:
            brightnessChanged = true
            playerScreen.brightness = CGFloat(value)
        case .volume:
            volume.set(value)
        }
        showHUD(kind, value: value)
    }

    private func showHUD(_ kind: PlayerHUD.Kind, value: Float) {
        hudTask?.cancel()
        if hud == nil {
            withAnimation(Motion.standard) { hud = PlayerHUD(kind: kind, value: value) }
        } else {
            hud = PlayerHUD(kind: kind, value: value)
        }
        let work = DispatchWorkItem {
            withAnimation(Motion.standard) { hud = nil }
        }
        hudTask = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    // MARK: Orientation

    private var activeScene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })
    }

    /// Icon of the rotate button: the shape a tap switches to (falls back to the old arrow if a symbol is missing).
    private var orientationSymbol: String {
        let preferred = isLandscapeUI ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate"
        return UIImage(systemName: preferred) != nil ? preferred : "rotate.right"
    }

    /// Portrait first: remembers how the app looked when the player opened and, if that was landscape, asks for portrait.
    /// Playback is not touched; the player view and its model stay the same while the screen turns.
    private func applyPortraitFirst() {
        guard let scene = activeScene else { return }
        entryWasLandscape = scene.interfaceOrientation.isLandscape
        if scene.interfaceOrientation.isLandscape { requestOrientation(.portrait) }
    }

    /// Rotate button: switches by the real current screen orientation.
    private func toggleOrientation() {
        let landscapeNow = activeScene?.interfaceOrientation.isLandscape ?? isLandscapeUI
        requestOrientation(landscapeNow ? .portrait : .landscape)
        scheduleHide()
    }

    /// On close: if the player left the screen in a different shape than it had when it opened, put that shape back.
    /// Nothing stays locked (the request is one-shot; the app still allows every orientation and turns freely again).
    private func restoreOrientation() {
        guard let entryLandscape = entryWasLandscape, let scene = activeScene else { return }
        guard scene.interfaceOrientation.isLandscape != entryLandscape else { return }
        requestOrientation(entryLandscape ? .landscape : .portrait)
    }

    private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
        activeScene?.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    }

    // MARK: Subtitles

    private var subtitleAlertBinding: Binding<Bool> {
        Binding(
            get: { subtitleError != nil },
            set: { shown in
                if !shown { subtitleError = nil }
            }
        )
    }

    private var subtitlesActive: Bool {
        subtitles.hasSubtitles && subtitles.isEnabled
    }

    /// CC menu: Off / loaded file / Load file / delay controls (delay only while a file is loaded).
    private var subtitleMenu: some View {
        Menu {
            Button {
                subtitles.setEnabled(false)
                scheduleHide()
            } label: {
                menuLabel("Off", checked: !subtitlesActive)
            }

            if subtitles.hasSubtitles {
                Button {
                    subtitles.setEnabled(true)
                    scheduleHide()
                } label: {
                    menuLabel(subtitles.sourceName ?? "Subtitles", checked: subtitles.isEnabled)
                }
            }

            Button {
                hideTask?.cancel()
                showSubtitleImporter = true
            } label: {
                Label("Load subtitle file\u{2026}", systemImage: "doc.badge.plus")
            }

            if subtitles.hasSubtitles {
                Section("Delay: \(subtitles.delayText)") {
                    Button {
                        subtitles.adjustDelay(by: -0.5)
                        scheduleHide()
                    } label: {
                        Label("Delay \u{2212}0.5 s", systemImage: "minus")
                    }
                    Button {
                        subtitles.adjustDelay(by: 0.5)
                        scheduleHide()
                    } label: {
                        Label("Delay +0.5 s", systemImage: "plus")
                    }
                    Button {
                        subtitles.resetDelay()
                        scheduleHide()
                    } label: {
                        Label("Reset delay", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(subtitles.delay == 0)
                }
            }
        } label: {
            PlayerGlassIcon(symbol: subtitlesActive ? "captions.bubble.fill" : "captions.bubble",
                            size: 38, iconSize: 16,
                            tint: subtitlesActive ? Theme.accent : .white)
        }
        .accessibilityLabel("Subtitles")
    }

    @ViewBuilder
    private func menuLabel(_ title: String, checked: Bool) -> some View {
        if checked {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }

    /// fileImporter result: a cancelled picker is silent, everything else that goes wrong shows the alert.
    private func handleSubtitleImport(_ result: Result<[URL], Error>) {
        defer { scheduleHide() }
        switch result {
        case .failure(let error):
            if (error as? CocoaError)?.code == .userCancelled { return }
            subtitleError = "The file couldn't be opened."
        case .success(let urls):
            guard let picked = urls.first else { return }
            importSubtitle(from: picked)
        }
    }

    /// Only a successful parse replaces the loaded subtitles; any failure leaves them (and the delay) untouched.
    private func importSubtitle(from url: URL) {
        guard Self.subtitleExtensions.contains(url.pathExtension.lowercased()) else {
            subtitleError = "Choose a .srt or .vtt subtitle file."
            return
        }
        switch readSubtitleData(from: url) {
        case .failure(let error):
            subtitleError = error.message
        case .success(let data):
            switch subtitles.load(data: data, name: url.deletingPathExtension().lastPathComponent) {
            case .success:
                subtitles.update(time: model.current)
            case .failure(let error):
                subtitleError = error.message
            }
        }
    }

    /// Reads the picked file inside its security scope. The scope ends here, before the data is parsed.
    private func readSubtitleData(from url: URL) -> Result<Data, NovaSubtitleLoadError> {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > NovaSubtitleParser.maxInputBytes {
            return .failure(.tooLarge)
        }
        guard let data = try? Data(contentsOf: url) else { return .failure(.unreadableEncoding) }
        return .success(data)
    }

    // MARK: Formatting

    private static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }

    private static func rateLabel(_ value: Float) -> String {
        String(format: "%gx", Double(value))
    }
}

// MARK: - Player chrome (glass buttons, pill, scrubber)

/// Round frosted-glass icon button face (the tap action stays on the surrounding Button / Menu).
private struct PlayerGlassIcon: View {
    let symbol: String
    var size: CGFloat = 44
    var iconSize: CGFloat = 18
    var tint: Color = .white

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: iconSize, weight: .semibold))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
            .contentShape(Circle())
    }
}

private extension View {
    /// Frosted-glass capsule behind a label (speed, quality download).
    func playerPill() -> some View {
        background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }
}

/// Seek bar: slim accent track, round thumb that grows while dragging, a time bubble above the thumb, and
/// VoiceOver adjust support (+/- 10 s). Same hooks as the old Slider: `onBegin` before the first change,
/// `value` updated while dragging, `onEnd` once on release.
private struct PlayerScrubber: View {
    @Binding var value: Double
    /// Length of the track in seconds (the player passes `max(duration, 1)`).
    let range: Double
    let format: (Double) -> String
    let onBegin: () -> Void
    let onEnd: () -> Void
    let onAdjust: (Double) -> Void

    @State private var dragging = false

    private var fraction: CGFloat {
        range > 0 ? CGFloat(min(max(value / range, 0), 1)) : 0
    }

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let trackHeight: CGFloat = dragging ? 8 : 4
            let thumb: CGFloat = dragging ? 22 : 14
            let bubbleWidth: CGFloat = 58

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.white.opacity(0.25))
                    .frame(height: trackHeight)
                Capsule()
                    .fill(Theme.accentGradient)
                    .frame(width: max(trackHeight, width * fraction), height: trackHeight)
                Circle()
                    .fill(Color.white)
                    .frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 1)
                    .offset(x: width * fraction - thumb / 2)
                if dragging {
                    Text(format(value))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(width: bubbleWidth, height: 26)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
                        .offset(x: min(max(width * fraction - bubbleWidth / 2, 0), max(width - bubbleWidth, 0)),
                                y: -34)
                        .transition(.opacity)
                }
            }
            .frame(width: width, height: geo.size.height, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if !dragging {
                            dragging = true
                            onBegin()
                        }
                        let position = min(max(drag.location.x / width, 0), 1)
                        value = Double(position) * range
                    }
                    .onEnded { _ in
                        dragging = false
                        onEnd()
                    }
            )
            .animation(Motion.spring, value: dragging)
        }
        .frame(height: 36)
        .accessibilityElement()
        .accessibilityLabel("Seek")
        .accessibilityValue("\(format(value)) of \(format(range))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onAdjust(10)
            case .decrement: onAdjust(-10)
            @unknown default: break
            }
        }
    }
}
