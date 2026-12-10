import SwiftUI

/// One place for animation timing so the whole app moves at the same calm, natural pace (~0.3 s).
enum Motion {
    /// Standard ease for sheets, tabs, list changes and content swaps.
    static let standard = Animation.easeInOut(duration: 0.32)
    /// Soft spring for interactive things (cards snapping back, buttons, pills).
    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
    /// Slower ease for large changes (theme crossfade, start page <-> web page).
    static let slow = Animation.easeInOut(duration: 0.4)
    /// Plain seconds for UIKit / DispatchQueue delays that should match `standard`.
    static let standardDuration: Double = 0.32
    /// Length of the fly-to-downloads animation.
    static let flightDuration: Double = 0.55
}
