import SwiftUI

extension PlayerView {
    // MARK: - Up next
    //
    // What comes after the chapter playing, plus the sleep timer when one is running — the two
    // things a listener checks without leaving the player.
    @ViewBuilder
    var upNextSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let credits = audioManager.creditsAtPlayhead {
                Button {
                    withHapticFeedback { audioManager.skipCreditsAtPlayhead() }
                } label: {
                    skipCreditsRow(credits.kind)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 4)
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.skipCreditsRow)
            }

            if let origin = audioManager.undoSeekOrigin {
                Button {
                    withHapticFeedback { audioManager.undoLastSeek() }
                } label: {
                    undoSeekRow(origin)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 4)
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.undoSeekRow)
            }

            if !upNextChapters.isEmpty {
                SectionLabel(NSLocalizedString("Up next", comment: "Player: next chapters section"))
                    .padding(.horizontal, 8)
                    .padding(.bottom, 2)

                ForEach(upNextChapters, id: \.id) { chapter in
                    Button {
                        withHapticFeedback { audioManager.seek(to: chapter.startTime) }
                    } label: {
                        upNextRow(chapter)
                    }
                    .buttonStyle(.plain)
                }
            }

            // Opens the whole queue rather than starting the book: one tap used to abandon the
            // book playing, with no way to see or reorder what came after.
            NextBookRowView(audiobook: audiobook, showingQueue: $showingQueue).equatable()

            if sleepTimeRemaining > 0 {
                Menu { sleepTimerMenuItems } label: { sleepTimerRow }
                    .simultaneousGesture(TapGesture().onEnded { withHapticFeedback {} })
                    .buttonStyle(.plain)
                    .padding(.top, 4)
            }
        }
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.upNextSection)
    }

    /// The two chapters after the one playing — the whole list when nothing is playing yet.
    var upNextChapters: [ChapterModel] {
        guard let current = currentChapter,
              let index = chapters.firstIndex(where: { $0.id == current.id }) else {
            return Array(chapters.prefix(2))
        }
        return Array(chapters.dropFirst(index + 1).prefix(2))
    }

    @ViewBuilder
    private func upNextRow(_ chapter: ChapterModel) -> some View {
        row(
            title: chapterTitle(chapter),
            trailing: max(chapter.endTime - chapter.startTime, 0).hoursMinutesFormatted
        ) {
            Text(verbatim: "\(chapter.chapterNumber)")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
    }

    /// One row of the up-next list: a small leading marker, a title, a duration.
    private func row<Leading: View>(
        title: String,
        trailing: String,
        @ViewBuilder leading: () -> Leading
    ) -> some View {
        UpNextRow(title: title, trailing: trailing, leading: leading)
    }

    /// "Back to 12:34", offered for a minute after a jump the listener may not have meant.
    private func undoSeekRow(_ origin: TimeInterval) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)

            Text(undoSeekTitle(origin))
            .font(.system(size: 13, weight: .medium))
            .monospacedDigit()

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glassCard(cornerRadius: 18)
        .contentShape(Rectangle())
    }

    /// "Back to 12:34", or what was skipped when the jump was the player's own.
    private func undoSeekTitle(_ origin: TimeInterval) -> String {
        let back = String(
            format: NSLocalizedString("Back to %@", comment: "Player: undo the last seek, with the position it left"),
            origin.clockFormatted
        )
        guard let skipped = audioManager.skippedCredits, skipped.origin == origin else { return back }
        let what = switch skipped.kind {
        case .opening: NSLocalizedString("Skipped opening credits", comment: "Player: playback just skipped the opening credits")
        case .closing: NSLocalizedString("Skipped closing credits", comment: "Player: playback just skipped the closing credits")
        }
        return "\(what) · \(back)"
    }

    /// Offered while credits play: one tap goes to where the audiobook picks up again.
    private func skipCreditsRow(_ kind: CreditsSpan.Kind) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "forward.end.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.tint)

            Text(
                kind == .opening
                    ? NSLocalizedString("Skip opening credits", comment: "Player: skip the opening credits playing now")
                    : NSLocalizedString("Skip closing credits", comment: "Player: skip the closing credits playing now")
            )
            .font(.system(size: 13, weight: .medium))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glassCard(cornerRadius: 18)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var sleepTimerRow: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(.tint)
                .frame(width: 8, height: 8)

            Text(
                String(
                    format: NSLocalizedString(
                        "Stops in %@",
                        comment: "Player: time left on the sleep timer"
                    ),
                    // Whole minutes would read "0m" through the last one.
                    sleepTimeRemaining < 60 ? sleepTimeRemaining.clockFormatted : sleepTimeRemaining.hoursMinutesFormatted
                )
            )
            .font(.system(size: 13, weight: .medium))
            .monospacedDigit()

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glassCard(cornerRadius: 18)
        .contentShape(Rectangle())
        .accessibilityIdentifier(AccessibilityIdentifiers.Player.sleepTimerRow)
    }
}
