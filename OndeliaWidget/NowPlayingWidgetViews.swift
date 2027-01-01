import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Now Playing Widget View
struct NowPlayingWidgetView: View {
    let entry: NowPlayingEntry
    @Environment(\.widgetFamily) var widgetFamily
    
    /// The sizes whose words are written over the cover.
    private var isOverCover: Bool {
        ![.systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline].contains(widgetFamily)
            && entry.audiobook != nil
    }

    var body: some View {
        sized.containerBackground(for: .widget) {
            NowPlayingBackground(cover: isOverCover ? entry.coverImage : nil)
        }
    }

    @ViewBuilder
    private var sized: some View {
        if [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(widgetFamily) {
            AccessoryNowPlayingView(entry: entry)
        } else if entry.audiobook == nil {
            NothingPlayingView()
        } else {
            playerView
        }
    }

    @ViewBuilder
    private var playerView: some View {
        switch widgetFamily {
        case .systemSmall:
            SmallNowPlayingView(entry: entry)
        case .systemMedium:
            MediumNowPlayingView(entry: entry)
        case .systemLarge:
            LargeNowPlayingView(entry: entry)
        case .systemExtraLarge:
            ExtraLargeNowPlayingView(entry: entry)
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            AccessoryNowPlayingView(entry: entry)
        case .systemExtraLargePortrait:
            ExtraLargeNowPlayingView(entry: entry)
        @unknown default:
            SmallNowPlayingView(entry: entry)
        }
    }
}

/// Shown until something has actually been played. The placeholder book belongs in Xcode's
/// gallery preview, not on a home screen.
struct NothingPlayingView: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "book.closed")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Nothing playing")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Play or pause, as large as a finger needs.
struct WidgetPlayButton: View {
    let isPlaying: Bool

    var body: some View {
        Button(intent: PlayPauseIntent()) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.title2)
                .widgetAccentable()
                .frame(width: 44, height: 44)
                .background(.quaternary, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? Text("Pause") : Text("Play"))
    }
}

// MARK: - Small Widget View
struct SmallNowPlayingView: View {
    let entry: NowPlayingEntry
    
    var body: some View {
        ZStack {
            FaintCover(cover: entry.coverImage)
            
            VStack(spacing: 6) {
                Spacer(minLength: 0)
                
                WidgetPlayButton(isPlaying: entry.isPlaying)
                
                if let audiobook = entry.audiobook {
                    Text(audiobook.title)
                        .font(.caption.weight(.medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(entry.inkOverCover)
        }
    }
}

// MARK: - Medium Widget View
struct MediumNowPlayingView: View {
    let entry: NowPlayingEntry
    
    var body: some View {
        HStack(spacing: 12) {
            // Cover art
            if let coverImage = entry.coverImage {
                WidgetCover(image: coverImage)
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary)
                    .frame(width: 60, height: 60)
                    .overlay {
                        Image(systemName: "book")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityHidden(true)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                if let audiobook = entry.audiobook {
                    // Title
                    Text(audiobook.title)
                        .font(.headline)
                        .lineLimit(1)
                        .foregroundStyle(.primary)
                    
                    // Author
                    Text(audiobook.author)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    
                    // Progress bar
                    ProgressView(value: audiobook.progress)
                        .progressViewStyle(.linear)
                        .scaleEffect(y: 0.5)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                    
                    // Time info
                    Text(entry.timeLeft)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(entry.spokenTimeLeft)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            
            WidgetPlayButton(isPlaying: entry.isPlaying)
                .foregroundStyle(.tint)
        }
    }
}

extension NowPlayingEntry {
    /// "3h 20m left".
    var timeLeft: String {
        String(localized: "\(max(duration - currentTime, 0).hoursMinutesFormatted) left")
    }

    /// "3 hours, 20 minutes left": VoiceOver reads a clock digit by digit.
    var spokenTimeLeft: String {
        String(localized: "\(max(duration - currentTime, 0).spelledOut) left")
    }

    /// For text over the cover, or over the widget's own background when there is none.
    var inkOverCover: Color { coverImage == nil ? .primary : .white }
}

// MARK: - Tinted and clear Home Screens
//
// There, WidgetKit keeps only how opaque each pixel is and draws it in one colour, so a picture, a
// gradient or a card comes out as a solid block. `.fullColor` is every other Home Screen.

/// A cover, in greys where the Home Screen has no colours.
struct WidgetCover: View {
    let image: UIImage

    var body: some View {
        Image(uiImage: image)
            .resizable()
            .widgetAccentedRenderingMode(.desaturated)
            .aspectRatio(contentMode: .fill)
    }
}

/// Behind the whole widget: the cover, darkened so that the words over it read, or the system's own material.
struct NowPlayingBackground: View {
    let cover: UIImage?

    var body: some View {
        if let cover {
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.8)],
                startPoint: .top,
                endPoint: .bottom
            )
            .background { WidgetCover(image: cover) }
        } else {
            Rectangle().fill(.regularMaterial)
        }
    }
}

/// The same cover on a tinted or clear Home Screen, which leaves out what is behind a widget. A gradient would be a
/// white veil there: the picture steps back instead.
struct FaintCover: View {
    let cover: UIImage?
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if let cover, renderingMode != .fullColor {
            Color.clear
                .overlay { WidgetCover(image: cover).opacity(0.35) }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
        }
    }
}
