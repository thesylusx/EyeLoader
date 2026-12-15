import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

/// Which downloaded files open in the custom player (only non-media files use Quick Look).
enum MediaKind {
    private static let playable: Set<String> = [
        "mp4", "m4v", "mov", "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac",
        "mkv", "webm", "avi", "mpg", "mpeg", "3gp", "3g2", "wmv", "flv", "ogv",
        "ogg", "oga", "opus", "wma", "mka", "amr"
    ]

    static func isPlayable(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if playable.contains(ext) { return true }
        guard !ext.isEmpty, let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .audiovisualContent) || type.conforms(to: .movie) || type.conforms(to: .audio)
    }
}

// MARK: - Model

final class MediaPlayerModel: ObservableObject {
    let player: AVPlayer
    private let item: AVPlayerItem

    @Published var isPlaying = false
    @Published var current: Double = 0
    @Published var duration: Double = 0
    @Published var rate: Float = 1.0
    @Published var failed = false
    @Published var hasVideo = true
    /// The picture is wider than tall (known as soon as the stream reports its size).
    @Published var isLandscapeVideo = false

    var isScrubbing = false
    private var reachedEnd = false
    private var audioCheckScheduled = false
    private var timeObserver: Any?
    private var observations: [NSKeyValueObservation] = []
    private var endObserver: NSObjectProtocol?
    /// Lock screen controls + remembered position (see PlayerExtras.swift).
    private var extras: PlayerExtras?

    /// `headers` (Referer / User-Agent / Cookie) are used for web streams so protected CDNs answer like they do to the
    /// page; `startAt` continues a web video where the page left off.
    init(url: URL, headers: [String: String] = [:], startAt: Double = 0) {
        let asset: AVURLAsset
        if headers.isEmpty {
            asset = AVURLAsset(url: url)
        } else {
            asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        }
        item = AVPlayerItem(asset: asset)
        player = AVPlayer(playerItem: item)
        // Start as soon as the first data is there; normal stall handling returns once playback runs (see observe()).
        player.automaticallyWaitsToMinimizeStalling = false
        configureAudioSession()
        observe()
        detectVideo()
        if startAt > 1 {
            current = startAt
            // Loose tolerance: lands on the nearest keyframe at once instead of decoding up to the exact frame.
            let tolerance = CMTime(seconds: 1.5, preferredTimescale: 600)
            player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600),
                        toleranceBefore: tolerance, toleranceAfter: tolerance)
        }
        extras = PlayerExtras(model: self, url: url)
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        // Activation can block for a while; keep it off the main thread so the picture is never held back.
        DispatchQueue.global(qos: .userInitiated).async { try? session.setActive(true) }
    }

    private func observe() {
        observations.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let playing = player.timeControlStatus != .paused
            DispatchQueue.main.async {
                guard let self else { return }
                if player.timeControlStatus == .playing, !player.automaticallyWaitsToMinimizeStalling {
                    player.automaticallyWaitsToMinimizeStalling = true
                }
                self.isPlaying = playing
            }
        })
        observations.append(item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if item.status == .failed { self.failed = true }
                if item.status == .readyToPlay { self.confirmAudioOnlyLater() }
                self.updateDuration(item.duration)
            }
        })
        observations.append(item.observe(\.duration, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async { self?.updateDuration(item.duration) }
        })
        // A picture size means there is video, whatever the track probe said first (streams report tracks late).
        observations.append(item.observe(\.presentationSize, options: [.new]) { [weak self] item, _ in
            guard item.presentationSize.width > 0 else { return }
            let wide = item.presentationSize.width > item.presentationSize.height
            DispatchQueue.main.async {
                guard let self else { return }
                self.hasVideo = true
                if self.isLandscapeVideo != wide { self.isLandscapeVideo = wide }
            }
        })

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self, !self.isScrubbing else { return }
            let seconds = time.seconds
            self.current = seconds.isFinite ? max(0, seconds) : 0
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            self?.reachedEnd = true
        }
    }

    private func updateDuration(_ time: CMTime) {
        let seconds = time.seconds
        if seconds.isFinite, seconds > 0 { duration = seconds }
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
        if reachedEnd {
            reachedEnd = false
            seek(to: 0)
        }
        player.defaultRate = rate
        player.play()
    }

    func pause() {
        player.pause()
    }

    func toggle() {
        if player.timeControlStatus == .paused { play() } else { pause() }
    }

    func stop() {
        // Saves the position and clears the lock screen entry before the player goes quiet.
        extras?.shutdown()
        extras = nil
        player.pause()
        // Deactivating can block; doing it off the main thread keeps the close (and the page video behind it) instant.
        let session = AVAudioSession.sharedInstance()
        DispatchQueue.global(qos: .utility).async {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func setRate(_ value: Float) {
        rate = value
        player.defaultRate = value
        if player.timeControlStatus != .paused { player.rate = value }
    }

    func seek(to seconds: Double) {
        let upper = duration > 0 ? duration : seconds
        let target = min(max(0, seconds), upper)
        reachedEnd = false
        current = target
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero)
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

final class PlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    private var foregroundObserver: NSObjectProtocol?
    private var attachedBefore = false

    /// Re-binds the player to the layer. A layer that lost its video output keeps the audio running while the
    /// screen stays black; binding again when the view re-enters the window (or the app returns) restores the picture.
    private func rebind() {
        guard let player = playerLayer.player else { return }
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

private struct PlayerSurface: UIViewRepresentable {
    let player: AVPlayer
    let gravity: AVLayerVideoGravity

    func makeUIView(context: Context) -> PlayerLayerView {
        let view = PlayerLayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = gravity
        return view
    }

    func updateUIView(_ view: PlayerLayerView, context: Context) {
        view.playerLayer.videoGravity = gravity
    }
}

// MARK: - Player screen

struct MediaPlayerView: View {
    let url: URL
    /// Shown instead of the file name (web videos use the page title).
    private let customTitle: String?
    /// Web videos: lets the download button list / save the qualities of the video being played (nil = no button).
    private let downloadSource: PlayerDownloadSource?
    /// Called once when the player goes away with the last position and whether it was playing
    /// (web videos use it to continue the page's own video at the same time).
    private let onClose: ((Double, Bool) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: MediaPlayerModel
    @StateObject private var volume = SystemVolume()

    @State private var controlsVisible = true
    @State private var fillScreen = false
    @State private var rotatedByUser = false
    @State private var hideTask: DispatchWorkItem?

    // Vertical swipe (left half brightness, right half volume)
    @State private var hud: PlayerHUD?
    @State private var hudTask: DispatchWorkItem?
    @State private var dragBase: Float?
    @State private var dragOrigin: CGFloat = 0
    @State private var originalBrightness: CGFloat?
    @State private var brightnessChanged = false

    private static let speeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    init(url: URL, title: String? = nil, headers: [String: String] = [:], startAt: Double = 0,
         downloadSource: PlayerDownloadSource? = nil,
         onClose: ((Double, Bool) -> Void)? = nil) {
        self.url = url
        self.customTitle = title
        self.downloadSource = downloadSource
        self.onClose = onClose
        _model = StateObject(wrappedValue: MediaPlayerModel(url: url, headers: headers, startAt: startAt))
    }

    private var displayTitle: String {
        if let t = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        return url.deletingPathExtension().lastPathComponent
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if model.hasVideo {
                PlayerSurface(player: model.player, gravity: fillScreen ? .resizeAspectFill : .resizeAspect)
                    .ignoresSafeArea()
            } else {
                audioArtwork
            }

            tapLayer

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
        .statusBarHidden(true)
        .preferredColorScheme(.dark)
        .onAppear {
            originalBrightness = playerScreen.brightness
            model.play()
            scheduleHide()
        }
        .onDisappear {
            hideTask?.cancel()
            hudTask?.cancel()
            // Report the last position before the player goes quiet (page video continues from here).
            let seconds = model.player.currentTime().seconds
            let last = seconds.isFinite ? max(0, seconds) : model.current
            onClose?(model.failed ? -1 : last, model.isPlaying && !model.failed)
            model.stop()
            if brightnessChanged, let originalBrightness { playerScreen.brightness = originalBrightness }
            if rotatedByUser { requestOrientation(.portrait) }
        }
        .onChange(of: model.isPlaying) { playing in
            if playing {
                scheduleHide()
            } else {
                hideTask?.cancel()
                withAnimation(Motion.standard) { controlsVisible = true }
            }
        }
        .onChange(of: model.isLandscapeVideo) { wide in
            if wide { rotateToLandscapeIfNeeded() }
        }
    }

    // MARK: Pieces

    private var audioArtwork: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform")
                .font(.system(size: 64, weight: .light))
                .foregroundColor(Theme.accent)
            Text(displayTitle)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 32)
        }
    }

    /// Tap toggles the controls, double-tap the left / right half skips 10 s,
    /// vertical swipe on the left half = brightness, on the right half = volume.
    private var tapLayer: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                half(kind: .brightness, height: geo.size.height, skip: -10)
                half(kind: .volume, height: geo.size.height, skip: 10)
            }
        }
        .ignoresSafeArea()
    }

    private func half(kind: PlayerHUD.Kind, height: CGFloat, skip: Double) -> some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { model.skip(by: skip); scheduleHide() }
            .onTapGesture { toggleControls() }
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in adjust(kind, drag: value, height: height) }
                    .onEnded { _ in dragBase = nil }
            )
    }

    private var failureView: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36))
                .foregroundColor(.white.opacity(0.8))
            Text("This file can't be played here.")
                .font(.system(size: 15))
                .foregroundColor(.white.opacity(0.8))
            HStack(spacing: 12) {
                ShareLink(item: url) {
                    Label("Open in another app", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
                .tint(.white)
                Button("Close") { closePlayer() }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
            }
        }
    }

    private var controls: some View {
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.65), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 110)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 170)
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
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .accessibilityLabel("Close player")

            Text(displayTitle)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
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
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func skipButton(_ symbol: String, label: String, delta: Double) -> some View {
        Button { model.skip(by: delta); scheduleHide() } label: {
            Image(systemName: symbol)
                .font(.system(size: 24))
                .foregroundColor(.white)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.white.opacity(0.14)))
        }
        .accessibilityLabel(label)
    }

    private var centerButtons: some View {
        HStack(spacing: 36) {
            skipButton("gobackward.10", label: "Back 10 seconds", delta: -10)

            Button { model.toggle() } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 74, height: 74)
                    .background(Circle().fill(Theme.accent.opacity(0.9)))
            }
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")

            skipButton("goforward.10", label: "Forward 10 seconds", delta: 10)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Text(Self.clock(model.current))
                    .frame(minWidth: 44, alignment: .leading)

                Slider(
                    value: Binding(get: { model.current }, set: { model.current = $0 }),
                    in: 0...max(model.duration, 1)
                ) { editing in
                    if editing {
                        model.beginScrub()
                        hideTask?.cancel()
                    } else {
                        model.endScrub()
                        scheduleHide()
                    }
                }
                .tint(Theme.accent)

                Text(Self.clock(model.duration))
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .font(.system(size: 12, weight: .medium).monospacedDigit())
            .foregroundColor(.white)

            HStack(spacing: 18) {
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
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 30)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                }
                .accessibilityLabel("Playback speed")

                Spacer()

                if model.hasVideo {
                    Button { rotate() } label: {
                        Image(systemName: "rotate.right").font(.system(size: 19))
                    }
                    .accessibilityLabel("Rotate")

                    Button {
                        withAnimation(Motion.standard) { fillScreen.toggle() }
                        scheduleHide()
                    } label: {
                        Image(systemName: fillScreen
                              ? "arrow.down.right.and.arrow.up.left"
                              : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 19))
                    }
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

    // MARK: Brightness / volume swipe

    private var playerScreen: UIScreen {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen ?? UIScreen.main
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

    private func rotate() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        let toLandscape = scene.interfaceOrientation.isPortrait
        rotatedByUser = true
        requestOrientation(toLandscape ? .landscape : .portrait)
        scheduleHide()
    }

    /// A wide video fills the screen in landscape right away, like fullscreen in the page's own player. Closing the
    /// player returns to portrait (the rotate button still switches by hand).
    private func rotateToLandscapeIfNeeded() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
            scene.interfaceOrientation.isPortrait else { return }
        rotatedByUser = true
        requestOrientation(.landscape)
    }

    private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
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
