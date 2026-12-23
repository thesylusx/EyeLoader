import SwiftUI
import UIKit

/// Custom start-page wallpaper picked from Photos (stored locally, downscaled).
final class WallpaperStore: ObservableObject {
    @Published private(set) var image: UIImage? = nil

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("wallpaper.jpg")
    }

    init() {
        if let data = try? Data(contentsOf: Self.fileURL), let saved = UIImage(data: data) {
            image = saved
        }
    }

    func set(data: Data) {
        guard let original = UIImage(data: data) else { return }
        let resized = original.downscaled(maxDimension: 1600)
        guard let jpeg = resized.jpegData(compressionQuality: 0.85) else { return }
        try? jpeg.write(to: Self.fileURL, options: .atomic)
        image = resized
    }

    func reset() {
        try? FileManager.default.removeItem(at: Self.fileURL)
        image = nil
    }
}

private extension UIImage {
    func downscaled(maxDimension: CGFloat) -> UIImage {
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return self }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        return UIGraphicsImageRenderer(size: newSize).image { _ in
            self.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

/// Start-page background: custom wallpaper (darkened) or the NovaSurf ocean gradient.
struct HeroBackground: View {
    @EnvironmentObject private var wallpaper: WallpaperStore

    var body: some View {
        ZStack {
            if let image = wallpaper.image {
                GeometryReader { geo in
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
                LinearGradient(
                    colors: [Color.black.opacity(0.25), Color.black.opacity(0.60)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(colors: [Theme.heroTop, Theme.heroBottom], startPoint: .top, endPoint: .bottom)
                RadialGradient(
                    colors: [Theme.accent.opacity(0.35), Color.clear],
                    center: UnitPoint(x: 0.5, y: 0.08),
                    startRadius: 0,
                    endRadius: 420
                )
            }
        }
        .ignoresSafeArea()
    }
}
