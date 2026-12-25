import LibraryModels
import SwiftUI

/// "Previously… 30 s", under Resume on the audiobook's page after some days away.
struct RecapButton: View {
    let audiobook: AudiobookModel
    /// The page has room to show the recap itself.
    var inPage = false
    private let player = RecapPlayer.shared
    private let notes = ChapterNotes.shared
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays

    static var title: String {
        NSLocalizedString("Previously…", comment: "The spoken recap of an audiobook, before it goes on")
    }

    static func seconds(_ time: TimeInterval) -> String {
        Duration.seconds(max(1, Int(time.rounded()))).formatted(.units(allowed: [.seconds], width: .narrow))
    }

    static func secondsLeft(_ time: TimeInterval) -> String { TimeInterval.timeLeftLabel(seconds(time)) }

    private var isPlaying: Bool { inPage && player.isActive(for: audiobook) && player.isInPage }

    var body: some View {
        Group {
            if isPlaying {
                Button {
                    withHapticFeedback(.medium) { player.toggle() }
                } label: {
                    label(
                        symbol: player.state == .speaking ? "pause.fill" : "play.fill",
                        time: player.recap == nil ? "" : Self.secondsLeft(player.timeLeft)
                    )
                }
                .disabled(player.recap == nil)
            } else if days > 0, notes.offersRecap(of: audiobook) {
                Button {
                    withHapticFeedback(.medium) { player.start(audiobook, inPage: inPage) }
                } label: {
                    label(symbol: "clock.arrow.circlepath", time: Self.seconds(notes.ready[audiobook.id]?.duration ?? 30))
                }
            }
        }
        .buttonStyle(.capsule(.quiet, height: 50))
        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.startButton)
        .animation(.easeInOut(duration: 0.2), value: notes.offersRecap(of: audiobook))
    }

    private func label(symbol: String, time: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).accessibilityHidden(true)
            Text(Self.title)
            Text(time).fontWeight(.regular).foregroundStyle(.secondary).monospacedDigit()
        }
    }
}
