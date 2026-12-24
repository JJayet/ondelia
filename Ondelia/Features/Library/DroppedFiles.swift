import SwiftUI
import UniformTypeIdentifiers

/// Audio files, folders and archives dragged onto the Library from Files or the Finder.
enum DroppedFiles {
    /// A folder first: it also answers to more general types.
    static let types: [UTType] = [.folder, .zip, .audio]

    /// Copies what was dropped somewhere the import can take its time over, then imports it.
    @MainActor
    static func importAll(_ providers: [NSItemProvider], into manager: AudiobookManager) {
        let staging = URL.temporaryDirectory.appending(path: "Dropped-\(UUID().uuidString)", directoryHint: .isDirectory)
        let (copies, continuation) = AsyncStream.makeStream(of: Result<URL, any Error>.self)
        var expected = 0
        // Asked for here and now: the items are only on offer while the drop is handled.
        for provider in providers {
            guard let type = types.first(where: { provider.hasItemConformingToTypeIdentifier($0.identifier) }) else { continue }
            // Each in a folder of its own: two can have the same name, and a shared one would
            // suggest its own name for the merged audiobook.
            let folder = staging.appending(path: "\(expected)", directoryHint: .isDirectory)
            expected += 1
            provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { @Sendable file, error in
                // The system deletes its file as soon as this returns.
                continuation.yield(Result { try keep(file, or: error, in: folder) })
            }
        }
        guard expected > 0 else { return }
        Task { [expected] in
            var files: [URL] = []
            for await copy in copies.prefix(expected) {
                switch copy {
                case .success(let file): files.append(file)
                case .failure(let error):
                    Log.library.error("Dropped file could not be read: \(error.localizedDescription)")
                    manager.importErrorMessage = error.localizedDescription
                }
            }
            guard !files.isEmpty else {
                try? FileManager.default.removeItem(at: staging)
                return
            }
            manager.handleImportRequest(urls: files) { _ in
                // Where they were dragged from still has them.
                try? FileManager.default.removeItem(at: staging)
            }
        }
    }

    static func keep(_ file: URL?, or error: (any Error)?, in folder: URL) throws -> URL {
        guard let file else { throw error ?? CocoaError(.fileReadUnknown) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let copy = folder.appending(path: file.lastPathComponent)
        try FileManager.default.copyItem(at: file, to: copy)
        // Told apart by its URL later on: a folder among files means they are not one audiobook.
        return folder.appending(path: file.lastPathComponent, directoryHint: .checkFileSystem)
    }
}

/// Takes dropped audiobooks, and says so while they are held over it.
struct AudiobookDropTarget: ViewModifier {
    let manager: AudiobookManager
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .onDrop(of: DroppedFiles.types, isTargeted: $isTargeted) { providers in
                DroppedFiles.importAll(providers, into: manager)
                return true
            }
            .overlay {
                if isTargeted {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(.tint, lineWidth: 3)
                        .background(.tint.opacity(0.08), in: .rect(cornerRadius: 28, style: .continuous))
                        .overlay {
                            Label(
                                NSLocalizedString("Drop to Import", comment: "Library: files are held over it"),
                                systemImage: "square.and.arrow.down"
                            )
                            .scaledFont(19, weight: .semibold)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 14)
                            .glassEffect(.regular, in: Capsule())
                        }
                        .padding(8)
                        .allowsHitTesting(false)
                }
            }
    }
}
