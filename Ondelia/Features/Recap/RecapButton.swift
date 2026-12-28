import LibraryModels
import SwiftUI

/// "Previously… 30 s", under Resume on the audiobook's page after some days away. It opens the page of it.
struct RecapButton: View {
    let audiobook: AudiobookModel
    let action: () -> Void
    private let notes = ChapterNotes.shared
    @AppStorage(RecapPlan.daysKey) private var days = RecapPlan.defaultDays

    static var title: String {
        NSLocalizedString("Previously…", comment: "The spoken recap of an audiobook, before it goes on")
    }

    /// "28 s", "1 min 10 s". `step` for one that is not counted down.
    static func time(_ time: TimeInterval, by step: Double = 1) -> String {
        let seconds = max(1, Int((time / step).rounded() * step))
        return Duration.seconds(seconds).formatted(
            seconds < 60 ? .units(allowed: [.seconds], width: .narrow) : .units(allowed: [.minutes, .seconds], width: .narrow)
        )
    }

    var body: some View {
        Group {
            if days > 0, notes.offersRecap(of: audiobook) {
                Button {
                    withHapticFeedback(.medium) { action() }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "clock.arrow.circlepath").font(.system(size: 17, weight: .semibold)).accessibilityHidden(true)
                        Text(Self.title)
                        if let recap = notes.told(.brief, of: audiobook) {
                            Text(Self.time(recap.duration, by: 5)).fontWeight(.regular).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
        }
        .buttonStyle(.capsule(.quiet, height: 50))
        .accessibilityIdentifier(AccessibilityIdentifiers.Recap.startButton)
        .animation(.easeInOut(duration: 0.2), value: notes.offersRecap(of: audiobook))
    }
}
