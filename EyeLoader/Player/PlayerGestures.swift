import SwiftUI
import MediaPlayer
import AVFoundation

/// On-screen feedback for the vertical swipe gestures (left half = brightness, right half = volume).
struct PlayerHUD: Equatable {
    enum Kind { case brightness, volume }
    var kind: Kind
    var value: Float
}

struct PlayerHUDView: View {
    let hud: PlayerHUD

    private var symbol: String {
        switch hud.kind {
        case .brightness:
            return hud.value < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if hud.value <= 0.01 { return "speaker.slash.fill" }
            return hud.value < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 22, height: 22)

            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule()
                    .fill(Color.white)
                    .frame(height: 110 * CGFloat(min(max(hud.value, 0), 1)))
            }
            .frame(width: 5, height: 110)

            Text("\(Int((hud.value * 100).rounded()))")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
        }
        .foregroundColor(.white)
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background(Capsule().fill(Color.black.opacity(0.55)))
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
    }
}

/// Reads and sets the system volume through a hidden MPVolumeView (also keeps the system volume popup away).
final class SystemVolume: ObservableObject {
    fileprivate weak var view: MPVolumeView?

    var level: Float { AVAudioSession.sharedInstance().outputVolume }

    func set(_ value: Float) {
        let slider = view?.subviews.compactMap { $0 as? UISlider }.first
        slider?.value = min(max(value, 0), 1)
    }
}

struct VolumeHost: UIViewRepresentable {
    let volume: SystemVolume

    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        volume.view = view
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {
        volume.view = view
    }
}
