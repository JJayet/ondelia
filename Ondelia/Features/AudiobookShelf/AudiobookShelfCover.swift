import AudiobookShelfClient
import SwiftUI

/// A square server cover, drawn like `CoverArtView`.
struct AudiobookShelfCover: View {
    let item: String
    var title = ""
    var size: CGFloat?
    var cornerRadius: CGFloat = 16
    var shadowOpacity = 0.35

    @State private var image: UIImage?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .frame(width: size, height: size)
            .overlay {
                if let image = image ?? AudiobookShelfImages.cached(item) {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
                } else {
                    placeholder
                }
            }
            .clipShape(shape)
            .background {
                // Measured only when it has to be: a page has dozens of them.
                if let size { shadow(side: size) } else { GeometryReader { shadow(side: $0.size.width) } }
            }
            .task(id: item) { await load() }
    }

    private func shadow(side: CGFloat) -> some View {
        CoverShadow(side: side, cornerRadius: cornerRadius, radius: 8, y: 4, opacity: shadowOpacity)
    }

    private var placeholder: some View {
        LinearGradient(
            colors: [Color.chosenAccent.opacity(0.55), Color.chosenAccent.opacity(0.2)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        // Bottom, not top: the top-leading corner carries the cloud badge.
        .overlay(alignment: .bottomLeading) {
            if (size ?? 100) >= 60 {
                Text(title)
                    .scaledFont(13, weight: .bold)
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .padding(10)
            }
        }
    }

    private func load() async {
        image = await AudiobookShelfImages.load(key: item, session: AudiobookShelfService.shared.session(forItem: item)) { server, token in
            AudiobookShelfAPI.coverRequest(server: server, token: token, item: item)
        }
    }
}

/// Server images fetched with the bearer header (`AsyncImage` cannot set one). Kept in memory
/// for scrolling back, and on disk so a relaunch does not fetch every cover of a big library
/// again.
@MainActor
enum AudiobookShelfImages {
    private static let cache = NSCache<NSString, UIImage>()

    /// Caches: the server holds the originals, so the system may purge these.
    nonisolated static var folder: URL {
        URL.cachesDirectory.appending(path: "AudiobookShelfImages", directoryHint: .isDirectory)
    }

    nonisolated private static func file(_ key: String) -> URL {
        folder.appending(path: AudiobookShelfAPI.safeFilename(key))
    }

    static func cached(_ key: String) -> UIImage? { cache.object(forKey: key as NSString) }

    /// `session`: the server to ask, and the token, when the image is on no disk.
    static func load(
        key: String,
        session: (server: URL, token: String)?,
        request: (URL, String) -> URLRequest
    ) async -> UIImage? {
        if let hit = cached(key) { return hit }
        let file = file(key)
        // Off the main thread: a grid of covers decoding from disk at once stutters the scroll.
        if let stored = await Task.detached(priority: .userInitiated, operation: {
            (try? Data(contentsOf: file)).flatMap(UIImage.init(data:))?.preparingForDisplay()
        }).value {
            cache.setObject(stored, forKey: key as NSString)
            return stored
        }
        guard let (server, token) = session,
              let (data, response) = try? await AudiobookShelfAPI.data(for: request(server, token)),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = await Task.detached(operation: { UIImage(data: data)?.preparingForDisplay() }).value
        else { return nil }
        cache.setObject(image, forKey: key as NSString)
        Task.detached(priority: .utility) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
        return image
    }

    /// Signed out: another account's covers have no business staying.
    static func forget() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: folder)
    }
}
