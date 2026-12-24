import Foundation
import AVFoundation
import UIKit

struct AudiobookMetadata {
    var title: String
    var author: String?
    let narrator: String?
    let duration: TimeInterval
    var coverImage: UIImage?
    /// The album the file belongs to. For a book split into per-chapter files this is the book
    /// title, which is the only place that name survives when the files come from a file provider.
    let album: String?
}

enum MetadataExtractor {
    /// Narrators have no common key. Audible and iTunes write `©nrt`, ID3 taggers use a `TXXX`
    /// frame described "narrator", and most rippers put the narrator in Composer.
    /// ponytail: the composer fallback trusts audiobook tagging habits; a real composer tag on
    /// a music file would land here too.
    static func narratorTag(in metadata: [AVMetadataItem]) async -> String? {
        var explicit: [AVMetadataItem] = []
        for item in metadata {
            let id = item.identifier?.rawValue.lowercased() ?? ""
            let info = ((try? await item.load(.extraAttributes))?[.info] as? String)?.lowercased() ?? ""
            if id.contains("%a9nrt") || id.contains("narrator") || info.contains("narrator") { explicit.append(item) }
        }
        let composer = metadata.filter {
            $0.identifier == .iTunesMetadataComposer || $0.identifier == .id3MetadataComposer
        }
        for item in explicit + composer {
            guard let raw = try? await item.load(.stringValue) else { continue }
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { return value }
        }
        return nil
    }

    /// What the file's tags say. A file that cannot be read has no duration.
    static func extractMetadata(from url: URL) async -> AudiobookMetadata {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }

        let asset = AVURLAsset(url: url)
        let duration = await loaded("duration") { try await asset.load(.duration).seconds } ?? 0
        let metadata = await loaded("tags") { try await asset.load(.metadata) } ?? []

        var title: String?
        var author: String?
        var album: String?
        var cover: UIImage?
        for item in metadata {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle: title = await text(of: item) ?? title
            case .commonKeyArtist: author = await text(of: item) ?? author
            case .commonKeyAlbumName: album = await text(of: item) ?? album
            case .commonKeyArtwork:
                let data: Data? = await loaded("cover") { try await item.load(.dataValue) } ?? nil
                cover = data.flatMap(UIImage.init(data:)) ?? cover
            default: break
            }
        }
        return AudiobookMetadata(
            title: title ?? album ?? url.deletingPathExtension().lastPathComponent,
            author: author,
            narrator: await narratorTag(in: metadata),
            duration: duration.isFinite ? duration : 0,
            coverImage: cover,
            album: album
        )
    }

    /// The tag's text; nil when it is blank.
    private static func text(of item: AVMetadataItem) async -> String? {
        let value: String? = await loaded("tag") { try await item.load(.stringValue) } ?? nil
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return value
    }

    /// One unreadable part leaves the others.
    private static func loaded<Value>(_ part: String, _ load: () async throws -> Value) async -> Value? {
        do {
            return try await load()
        } catch {
            Log.library.debug("⚠️ MetadataExtractor: No \(part, privacy: .public): \(error.localizedDescription)")
            return nil
        }
    }

    static func extractChapters(from url: URL) async -> [ChapterInfo] {
        // Ensure we have access to the security-scoped resource if needed
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { 
            if hasAccess { 
                url.stopAccessingSecurityScopedResource() 
            }
        }
        
        let asset = AVURLAsset(url: url)
        
        do {
            let locales = try? await asset.load(.availableChapterLocales)
            guard let first = locales?.first else { return [] }

            let chapterMetadata = try await asset.loadChapterMetadataGroups(withTitleLocale: first)
            var chapters: [ChapterInfo] = []
            
            for (index, chapterGroup) in chapterMetadata.enumerated() {
                let timeRange = chapterGroup.timeRange
                let startTime = timeRange.start.seconds
                let endTime = timeRange.end.seconds
                
                var chapterTitle: String?
                
                for item in chapterGroup.items {
                    if let key = item.commonKey, key == .commonKeyTitle {
                        if let titleValue = try? await item.load(.stringValue) {
                            chapterTitle = titleValue
                        }
                    }
                }
                
                let chapter = ChapterInfo(
                    title: chapterTitle,
                    startTime: startTime.isFinite ? startTime : 0,
                    endTime: endTime.isFinite ? endTime : 0,
                    chapterNumber: index + 1
                )
                chapters.append(chapter)
            }
            
            return chapters
            
        } catch {
            Log.library.debug("Failed to extract chapters: \(error)")
            return []
        }
    }
}

struct ChapterInfo {
    let title: String?
    let startTime: TimeInterval
    let endTime: TimeInterval
    let chapterNumber: Int
}
