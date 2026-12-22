import Foundation

/// Which files are audio, by name. One list: a format the importer took and the player did not
/// know was an audiobook with chapters missing.
nonisolated enum AudioFile {
    /// Audiobook formats first: where several files share a name, the first one found is it.
    static let extensions = ["m4b", "m4a", "mp3", "aac", "wav", "flac", "opus", "ogg", "aiff", "aif"]

    static func isAudio(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }
}
