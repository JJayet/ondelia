import LibraryModels
import SwiftUI

// MARK: - What it says
extension FinishView {
    var news: some View {
        VStack(spacing: 0) {
            FinishedMark().padding(.bottom, 14).rises(0, by: 54, every: 0.06, after: 0.2)
            Text(NSLocalizedString("Completed", comment: "Filter: completed books"))
                .scaledFont(29, weight: .bold)
                .accessibilityAddTraits(.isHeader)
                .rises(1, by: 54, every: 0.06, after: 0.2)
            Text(finish.book.title ?? AudiobookModel.unknownTitle)
                .scaledFont(17, weight: .semibold)
                .lineLimit(2)
                .padding(.top, 8)
                .rises(2, by: 54, every: 0.06, after: 0.2)
            if let listen {
                Text(listen).scaledFont(15).opacity(0.84).padding(.top, 5).rises(3, by: 54, every: 0.06, after: 0.2)
            }
            // Nothing to go on to: the way out.
            if finish.next == nil, !isLibrarianOn {
                Button(NSLocalizedString("Done", comment: "Done button")) { withHapticFeedback { putOff() } }
                    .buttonStyle(.capsule(.quiet))
                    .padding(.top, 22)
                    .padding(.horizontal, 28)
                    .rises(4, by: 54, every: 0.06, after: 0.2)
            }
        }
        .multilineTextAlignment(.center)
        .transition(.opacity.animation(.easeOut(duration: 0.15)))
    }

    /// "15h 52m of listening, December 3 – 26".
    private var listen: String? {
        guard let listen = ReadingStatistics.shared.stats.lastListen(of: finish.book.id), listen.seconds >= 60 else { return nil }
        let days = (listen.start..<max(.now, listen.start)).formatted(.interval.day().month(.wide))
        return String(
            format: NSLocalizedString("%1$@ of listening, %2$@", comment: "End of an audiobook: how long it took, and between which days"),
            listen.seconds.hoursMinutesFormatted, days
        )
    }

    var offer: some View {
        VStack(spacing: 0) {
            Text(overline)
                .scaledFont(14.5, weight: .semibold)
                .monospacedDigit()
                .contentTransition(.numericText(countsDown: true))
                .accentText()
                .rises(0, by: 90, every: 0.045, after: 0.1)
            Text(finish.next?.title ?? NSLocalizedString("The Librarian has an idea", comment: "End of an audiobook, with none to follow"))
                .scaledFont(24, weight: .bold)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 5)
                .rises(1, by: 90, every: 0.045, after: 0.1)
            Text(details)
                .scaledFont(14.5)
                .opacity(0.82)
                .lineLimit(problem == nil ? 2 : 4)
                .padding(.top, 5)
                .padding(.bottom, 22)
                .rises(2, by: 90, every: 0.045, after: 0.1)
            buttons.padding(.horizontal, 28)
        }
        .multilineTextAlignment(.center)
        .transition(.identity)
    }

    private var overline: String {
        guard finish.next != nil else {
            return NSLocalizedString("What now?", comment: "End of an audiobook, with none to follow")
        }
        guard let startsIn else { return NSLocalizedString("Up Next", comment: "Section title for the play queue") }
        return String(
            format: NSLocalizedString("Up Next in %d s", comment: "End of an audiobook: the seconds before the next one starts by itself"),
            startsIn
        )
    }

    private var details: String {
        if let problem { return problem }
        guard let next = finish.next else {
            return String(
                format: NSLocalizedString("For after %@", comment: "End of an audiobook: under The Librarian has an idea"),
                finish.book.title ?? AudiobookModel.unknownTitle
            )
        }
        let started = next.book.flatMap { $0.currentPosition > 0 ? $0.timeLeft.timeLeftInline : nil }
        return [next.author, started ?? next.duration.hoursMinutesFormatted].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var buttons: some View {
        VStack(spacing: 4) {
            Group {
                if let next = finish.next {
                    Button { withHapticFeedback(.medium) { start() } } label: {
                        Label(
                            (next.book?.currentPosition ?? 0) > 0
                                ? NSLocalizedString("Resume", comment: "Resume button")
                                : NSLocalizedString("Start", comment: "Book page: play an audiobook never listened to"),
                            systemImage: "play.fill"
                        )
                    }
                    .disabled(isStarting)
                } else {
                    Button(NSLocalizedString("Ask the Librarian", comment: "End of an audiobook, with none to follow")) {
                        withHapticFeedback(.medium) { askLibrarian() }
                    }
                }
            }
            .buttonStyle(.capsule())
            .rises(3, by: 90, every: 0.045, after: 0.1)

            plain(NSLocalizedString("Later", comment: "Onboarding: leave without books"), action: putOff)
                .accessibilityIdentifier(AccessibilityIdentifiers.Player.finishLater)
                .rises(4, by: 90, every: 0.045, after: 0.1)

            if finish.next != nil, isLibrarianOn {
                Button { withHapticFeedback { askLibrarian() } } label: {
                    HStack(spacing: 10) {
                        LibrarianOrb(size: 22)
                        Text(NSLocalizedString("Another idea?", comment: "End of an audiobook: ask the Librarian instead"))
                    }
                    .scaledFont(16, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .rises(5, by: 90, every: 0.045, after: 0.1)
            }
        }
    }

    private func plain(_ title: String, action: @escaping () -> Void) -> some View {
        Button { withHapticFeedback { action() } } label: {
            Text(title)
                .scaledFont(16, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
