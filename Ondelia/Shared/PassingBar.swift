import SwiftUI

/// Over the bottom of a screen: what was just done, and the way back.
struct UndoBar: View {
    let label: String
    let undoIdentifier: String
    let undo: () -> Void
    let close: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Text(label)
                .scaledFont(15, weight: .medium)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { withHapticFeedback { undo() } } label: {
                Text(NSLocalizedString("Undo", comment: "Up Next: put back what was just taken out"))
                    .scaledFont(15, weight: .bold)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.text)
            .accessibilityIdentifier(undoIdentifier)
            Button { withHapticFeedback { close() } } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).frame(width: 44)
            }
            .buttonStyle(.text)
            .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
        }
        .foregroundStyle(Color(uiColor: .systemBackground))
        .padding(.leading, 18)
        .padding(.vertical, 3)
        .background(Color.primary, in: .rect(cornerRadius: 25))
        .shadow(color: .black.opacity(0.3), radius: 15, y: 10)
        .frame(maxWidth: 460)
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .onAppear { AccessibilityNotification.Announcement(label).post() }
    }
}

extension View {
    /// For what shows itself over a screen and leaves on its own: long enough to be read, and for as long as it takes
    /// with VoiceOver or Switch Control, which have to find it first.
    func passes(after seconds: Double = 12, leave: @escaping () -> Void) -> some View {
        task {
            repeat {
                try? await Task.sleep(for: .seconds(seconds))
            } while !Task.isCancelled && (UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning)
            if !Task.isCancelled { leave() }
        }
    }

    /// The way back from Mark as Read, over each tab where an audiobook can be marked.
    func offersReadUndo() -> some View { modifier(ReadUndo()) }
}

private struct ReadUndo: ViewModifier {
    private let marks = ReadMarks.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let mark = marks.last {
                    UndoBar(label: mark.label, undoIdentifier: AccessibilityIdentifiers.Library.undoReadMark) {
                        marks.undo()
                    } close: {
                        marks.forget()
                    }
                    .passes { marks.forget() }
                    .id(mark.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.3), value: marks.last?.id)
    }
}
