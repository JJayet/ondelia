import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Large Widget View
struct LargeNowPlayingView: View {
    let entry: NowPlayingEntry
    
    var body: some View {
        VStack(spacing: 16) {
            // Cover art and info
            HStack(spacing: 16) {
                if let coverImage = entry.coverImage {
                    WidgetCover(image: coverImage)
                        .frame(width: 80, height: 80)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.quaternary)
                        .frame(width: 80, height: 80)
                        .overlay {
                            Image(systemName: "book")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityHidden(true)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    if let audiobook = entry.audiobook {
                        Text(audiobook.title)
                            .font(.headline)
                            .lineLimit(2)
                            .foregroundStyle(.primary)
                        
                        Text(audiobook.author)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        
                        if let chapterTitle = audiobook.chapterTitle {
                            Text(chapterTitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                
                Spacer()
                
                // Playback status
                VStack {
                    WidgetPlayButton(isPlaying: entry.isPlaying)
                        .foregroundStyle(.tint)
                    Text(entry.isPlaying ? "Playing" : "Paused")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            
            // Progress section
            if let audiobook = entry.audiobook {
                VStack(spacing: 8) {
                    ProgressView(value: audiobook.progress)
                        .progressViewStyle(.linear)
                        .widgetAccentable()
                        .accessibilityHidden(true)

                    HStack {
                        Text(entry.currentTime.clockFormatted)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        
                        Spacer()
                        
                        Text(entry.duration.clockFormatted)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(entry.spokenTimeLeft)
                }
            }
        }
    }
}

// MARK: - Extra Large Widget View
struct ExtraLargeNowPlayingView: View {
    let entry: NowPlayingEntry
    
    var body: some View {
        ZStack {
            FaintCover(cover: entry.coverImage)
            
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                
                if let audiobook = entry.audiobook {
                    // Title and author
                    VStack(spacing: 4) {
                        Text(audiobook.title)
                            .font(.title2.weight(.semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                        
                        Text(audiobook.author)
                            .font(.subheadline)
                            .opacity(0.8)
                            .lineLimit(1)
                    }

                    // Chapter info
                    if let chapterTitle = audiobook.chapterTitle {
                        Text(chapterTitle)
                            .font(.caption)
                            .opacity(0.8)
                            .lineLimit(1)
                    }

                    // Progress
                    VStack(spacing: 8) {
                        ProgressView(value: audiobook.progress)
                            .progressViewStyle(.linear)
                            .tint(entry.inkOverCover)
                            .widgetAccentable()
                            .accessibilityHidden(true)
                        
                        HStack {
                            Text(entry.currentTime.clockFormatted)
                                .accessibilityLabel(entry.spokenTimeLeft)
                            Spacer()
                            WidgetPlayButton(isPlaying: entry.isPlaying)
                            Spacer()
                            Text(entry.duration.clockFormatted)
                                .accessibilityHidden(true)
                        }
                        .font(.caption)
                    }
                    .padding(.horizontal)
                }
            }
            .foregroundStyle(entry.inkOverCover)
        }
    }
}
