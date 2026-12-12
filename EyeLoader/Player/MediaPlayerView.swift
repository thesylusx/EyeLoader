import SwiftUI
import AVFoundation

/// Which downloaded files open in the custom player (everything else keeps using Quick Look).
enum MediaKind {
    private static let playable: Set<String> = [
        "mp4", "m4v", "mov", "mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"
    ]

    static func isPlayable(_ url: URL) -> Bool {
        playable.contains(url.pathExtension.lowercased())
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

    var isScrubbing = false
    private var reachedEnd = false
    private var timeObserver: Any?
    private var observations: [NSKeyValueObservation] = []
    private var endObserver: NSObjectProtocol?
    /// Lock screen controls + remembered position (see PlayerExtras.swift).
    private var extras: PlayerExtras?

    init(url: URL) {
        item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        configureAudioSession()
        observe()
        detectVideo()
        extras = PlayerExtras(model: self, url: url)
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    private func observe() {
        observations.append(player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let playing = player.timeControlStatus != .paused
            DispatchQueue.main.async { self?.isPlaying = playing }
        })
        observations.append(item.observe(\.status, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if item.status == .failed { self.failed = true }
                self.updateDuration(item.duration)
            }
        })
        observations.append(item.observe(\.duration, options: [.new]) { [weak self] item, _ in
            DispatchQueue.main.async { self?.updateDuration(item.duration) }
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

    private func detectVideo() {
        let asset = item.asset
        Task { [weak self] in
            let tracks = try? await asset.loadTracks(withMediaType: .video)
            let found = !(tracks?.isEmpty ?? true)
            await MainActor.run { self?.hasVideo = found }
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
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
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

    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: MediaPlayerModel

    @State private var controlsVisible = true
    @State private var fillScreen = false
    @State private var rotatedByUser = false
    @State private var hideTask: DispatchWorkItem?

    private static let speeds: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]

    init(url: URL) {
        self.url = url
        _model = StateObject(wrappedValue: MediaPlayerModel(url: url))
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
        }
        .statusBarHidden(true)
        .preferredColorScheme(.dark)
        .onAppear {
            model.play()
            scheduleHide()
        }
        .onDisappear {
            hideTask?.cancel()
            model.stop()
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
    }

    // MARK: Pieces

    private var audioArtwork: some View {
        VStack(spacing: 14) {
            Image(systemName: "waveform")
                .font(.system(size: 64, weight: .light))
                .foregroundColor(Theme.accent)
            Text(url.deletingPathExtension().lastPathComponent)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.white.opacity(0.85))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .padding(.horizontal, 32)
        }
    }

    /// Tap anywhere toggles the controls; double-tap the left / right half skips 10 s.
    private var tapLayer: some View {
        HStack(spacing: 0) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { model.skip(by: -10); scheduleHide() }
                .onTapGesture { toggleControls() }
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) { model.skip(by: 10); scheduleHide() }
                .onTapGesture { toggleControls() }
        }
        .ignoresSafeArea()
    }

    private var failureView: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 36))
                .foregroundColor(.white.opacity(0.8))
            Text("This file can't be played here.")
                .font(.system(size: 15))
                .foregroundColor(.white.opacity(0.8))
            Button("Close") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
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
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.white.opacity(0.16)))
            }
            .accessibilityLabel("Close player")

            Text(url.lastPathComponent)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.white)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var centerButtons: some View {
        HStack(spacing: 44) {
            Button { model.skip(by: -10); scheduleHide() } label: {
                Image(systemName: "gobackward.10").font(.system(size: 30))
            }
            .accessibilityLabel("Back 10 seconds")

            Button { model.toggle() } label: {
                Image(systemName: model.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 68))
            }
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")

            Button { model.skip(by: 10); scheduleHide() } label: {
                Image(systemName: "goforward.10").font(.system(size: 30))
            }
            .accessibilityLabel("Forward 10 seconds")
        }
        .foregroundColor(.white)
    }

    private var bottomBar: some View {
        VStack(spacing: 6) {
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

            HStack(spacing: 14) {
                Text(Self.clock(model.current))
                Text("/").foregroundColor(.white.opacity(0.4))
                Text(Self.clock(model.duration))
                Spacer()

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
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(Capsule().fill(Color.white.opacity(0.16)))
                }
                .accessibilityLabel("Playback speed")

                if model.hasVideo {
                    Button { rotate() } label: {
                        Image(systemName: "rotate.right").font(.system(size: 18))
                    }
                    .accessibilityLabel("Rotate")

                    Button {
                        withAnimation(Motion.standard) { fillScreen.toggle() }
                        scheduleHide()
                    } label: {
                        Image(systemName: fillScreen
                              ? "arrow.down.right.and.arrow.up.left"
                              : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 18))
                    }
                    .accessibilityLabel("Fullscreen")
                }
            }
            .font(.system(size: 13, weight: .medium).monospacedDigit())
            .foregroundColor(.white)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    // MARK: Behaviour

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

    private func rotate() {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }) else { return }
        let toLandscape = scene.interfaceOrientation.isPortrait
        rotatedByUser = true
        requestOrientation(toLandscape ? .landscape : .portrait)
        scheduleHide()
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
