import SwiftUI
import ImageIO

// Cache decoded thumbnails by game and purpose, never full-resolution source files.
actor ArtworkCache {
    static let shared = ArtworkCache()
    private let images = NSCache<NSString, CGImage>()
    private let root = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Steam/appcache/librarycache")

    init() {
        images.totalCostLimit = 64 * 1024 * 1024
        images.countLimit = 180
    }

    static func candidates(in root: URL, appID: Int, hero: Bool) -> [URL] {
        let folder = root.appendingPathComponent(String(appID))
        let fm = FileManager.default
        let children = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                                                      options: [.skipsHiddenFiles])) ?? []
        // New Steam clients also keep artwork one level below the game folder.
        let folders = [folder] + children.filter {
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let headers = ["library_header", "header"]
        let names = hero ? ["library_hero"] + headers : headers + ["library_hero"]
        let legacy = root.appendingPathComponent("\(appID)_header.jpg")
        return names.flatMap { name in
            folders.map { $0.appendingPathComponent(name + ".jpg") }
        } + [legacy]
    }

    func image(for id: Int, hero: Bool) -> CGImage? {
        let key = "\(id)-\(hero)" as NSString
        if let hit = images.object(forKey: key) { return hit }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: hero ? 1920 : 640
        ]
        for url in Self.candidates(in: root, appID: id, hero: hero) {
            if Task.isCancelled { return nil }
            guard FileManager.default.fileExists(atPath: url.path),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { continue }
            images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
            return image
        }
        return nil
    }
}

struct GameArtwork: View {
    let game: GameItem
    var hero = false
    @State private var image: CGImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                } else {
                    let hue = Double(game.name.utf8.reduce(0) { ($0 * 31 + Int($1)) % 360 }) / 360
                    LinearGradient(colors: [Color(hue: hue, saturation: 0.48, brightness: 0.48),
                                            Color(white: 0.11)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    ForEach(1...6, id: \.self) { i in
                        Circle().stroke(.white.opacity(0.12), lineWidth: 1)
                            .scaleEffect(Double(i) * 0.42).offset(x: geo.size.width * 0.38)
                    }
                    Text(game.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined())
                        .font(.system(size: geo.size.height * 0.44, weight: .semibold, design: .serif).italic())
                        .foregroundStyle(.white)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
        .task(id: game.id) {
            image = nil
            guard let id = game.appid else { return }
            let result = await ArtworkCache.shared.image(for: id, hero: hero)
            if !Task.isCancelled { image = result }
        }
    }
}
