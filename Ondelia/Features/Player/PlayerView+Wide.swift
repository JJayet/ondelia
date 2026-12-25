import LibraryModels
import SwiftUI

extension PlayerView {
    // MARK: - Wide layout (design 6a / 6c)
    //
    // Regular width (iPad, Mac): cover and identity up top with the resume pill, the chapter
    // table filling the middle, and the transport docked across the bottom with the scrubber.
    @ViewBuilder
    var wideLayout: some View {
        VStack(spacing: 0) {
            wideTopBar.padding(.horizontal, 24)

            HStack(alignment: .top, spacing: 32) {
                CoverArtView(audiobook: audiobook, size: 222, cornerRadius: 22, shadowOpacity: 0.7)
                    .id(audiobook.id)

                VStack(alignment: .leading, spacing: 0) {
                    if let eyebrow {
                        Text(eyebrow.uppercased())
                            .scaledFont(11.5, weight: .semibold)
                            .tracking(1.8)
                            .foregroundStyle(.tint)
                            .padding(.bottom, 8)
                    }

                    Text(audiobook.title ?? AudiobookModel.unknownTitle)
                        .scaledFont(34, weight: .bold)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)

                    Text(credits)
                        .scaledFont(17)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .padding(.top, 6)

                    metaChips.padding(.top, 16)

                    HStack(spacing: 11) {
                        resumePill
                        chipRow.frame(maxWidth: 380)
                    }
                    .padding(.top, 22)
                }
                .accessibilityElement(children: .contain)
            }
            .padding(.top, 6)
            .padding(.horizontal, 24)

            chapterTable
                .padding(.top, 28)
                .padding(.horizontal, 24)

            playerTips
                .padding(.top, 12)
                .padding(.horizontal, 24)

            if embedded {
                // The accessory bar below plays and skips; the scrubber is the one thing it
                // has no room for.
                ChapterScrubber(chapters: chapters)
                    .padding(.horizontal, 24)
                    .padding(.top, 16)
                    .padding(.bottom, 12)
            } else {
                transportBar
                    .padding(.top, 16)
                    .padding(.bottom, 6)
            }
        }
    }

    // MARK: Top bar

    /// The breadcrumb, "Series · Mistborn", and AirPlay. Closing lives in the transport bar.
    @ViewBuilder
    var wideTopBar: some View {
        HStack {
            if let collection = owningCollection {
                Text("\(collection.isSeries ? NSLocalizedString("Series", comment: "Collection kind: Hardcover series") : NSLocalizedString("Collections", comment: "Section title for collections")) · \(collection.name)")
                    .scaledFont(13.5)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            RoutePickerButton()
        }
        .frame(height: 38)
        .padding(.top, 12)
    }

    private var owningCollection: CollectionModel? {
        audiobookManager.collections.first { $0.bookIDs.contains(audiobook.id) }
    }

    /// "Mistborn · Volume 1" over the title, when the book belongs somewhere. Same rule as the
    /// collection screen: Hardcover's number in a series, the row's place in a hand-made
    /// collection, where Hardcover's number is from some other series.
    var eyebrow: String? {
        guard let collection = owningCollection else { return nil }
        let number: String? = collection.isSeries
            ? audiobook.hardcover?.volumeNumber
            : audiobookManager.orderedBooks(in: collection).firstIndex { $0.id == audiobook.id }.map { "\($0 + 1)" }
        guard let number else { return collection.name }
        return "\(collection.name) · "
            + String(format: NSLocalizedString("Volume %@", comment: "Position in a series: 1, or 1.5"), number)
    }

    // MARK: Identity

    @ViewBuilder
    var metaChips: some View {
        HStack(spacing: 9) {
            metaChip(audiobook.duration.hoursMinutesFormatted)
            // The chapter count is in the table's tally. On this device is the normal case and
            // streaming plays anyway; only a book that cannot play is news.
            // `isOnDevice` first: it says when that changes, which the disk does not. It is empty
            // until the library has been read.
            if !audiobookManager.isOnDevice(audiobook), !audiobookManager.hasFile(audiobook),
               !AudiobookShelfService.shared.canStream(audiobook) {
                metaChip(NSLocalizedString("Not on this device", comment: "Missing audio badge"), dot: .secondary)
            }
        }
    }

    private func metaChip(_ text: String, dot: Color? = nil) -> some View {
        HStack(spacing: 7) {
            if let dot { Circle().fill(dot).frame(width: 6, height: 6) }
            Text(text)
        }
        .foregroundStyle(.secondary)
        .glassPill(height: 30)
    }

    /// The accent pill: play/pause plus where the book is, "Chapter 14 · 17:22".
    private var resumePill: some View {
        let chapters = chapters
        return AtPlayhead { time in
            let position = positionLabel(in: chapters, at: time)
            Button {
                withHapticFeedback(.medium) {
                    if audioManager.playbackState != .loading { audioManager.togglePlayback() }
                }
            } label: {
                HStack(spacing: 10) {
                    PlayPauseIcon(tint: .white)
                        .controlSize(.small)
                        .font(.system(size: 14, weight: .bold))
                    Text(position)
                        .scaledFont(15, weight: .semibold)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(height: 44)
                .background(.tint, in: Capsule(style: .continuous))
                .shadow(color: themeManager.accentColor.color.opacity(0.35), radius: 14, y: 8)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PlayPauseIcon.label(for: audioManager.playbackState))
            .accessibilityValue(position)
        }
    }

    /// "Chapter 14 · 17:22": the chapter and the position inside it.
    private func positionLabel(in chapters: [ChapterModel], at time: TimeInterval) -> String {
        guard let chapter = chapters.current(at: time) else { return time.clockFormatted }
        return "\(chapter.displayTitle) · \((time - chapter.startTime).clockFormatted)"
    }

    // MARK: Chapters

    var chapterTable: some View {
        // Equatable: the table is not built again with the rest of the player.
        WideChapterListView(audiobook: audiobook).equatable()
    }

    // MARK: Transport

    /// Docked across the bottom: the scrubber, then cover, chapter and times, the transport,
    /// and the way out.
    @ViewBuilder
    private var transportBar: some View {
        let chapters = chapters
        VStack(spacing: 14) {
            ChapterScrubber(chapters: chapters)

            HStack(spacing: 18) {
                CoverArtView(audiobook: audiobook, size: 50, cornerRadius: 10)

                AtPlayhead { time in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(chapterTitle(in: chapters, at: time))
                            .scaledFont(15.5, weight: .semibold)
                            .lineLimit(1)
                        Text(chapterTimes(in: chapters, at: time))
                            .scaledFont(13)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 230, alignment: .leading)

                Spacer(minLength: 8)

                playbackControls(chapterSkips: false)
                    .frame(width: 300)

                Spacer(minLength: 8)

                Button {
                    withHapticFeedback { closePlayer() }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 40, height: 40)
                        .glassEffect(.regular, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Close Player", comment: "Close player accessibility label"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.closeButton)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .glassCard(cornerRadius: 26)
    }

    /// "17:22 · -33:38": into the chapter, and left in it.
    private func chapterTimes(in chapters: [ChapterModel], at time: TimeInterval) -> String {
        guard let chapter = chapters.current(at: time) else { return time.clockFormatted }
        let left = String(
            format: NSLocalizedString("-%@", comment: "Player: time remaining, negative clock format"),
            max(chapter.endTime - time, 0).clockFormatted
        )
        return "\((time - chapter.startTime).clockFormatted) · \(left)"
    }
}
