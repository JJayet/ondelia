import SwiftUI

/// The name of the chapter playing and its place. A new one comes in from the side it is on.
struct ChapterHeading: View {
    let index: Int?
    let title: String
    let line: String
    let showsChevron: Bool
    @State private var previous: Int?

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 7) {
                Text(title)
                    .scaledFont(20, weight: .bold)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.center)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .scaledSymbol(13, weight: .semibold)
                        .foregroundStyle(Color.quietText)
                }
            }
            Text(line)
                .scaledFont(14)
                .foregroundStyle(Color.quietText)
                .lineLimit(1)
        }
        .nudges(
            from: CGSize(width: (index ?? 0) < (previous ?? 0) ? -34 : 34, height: 0), fades: true, trigger: index
        )
        .onChange(of: index, initial: true) { _, index in previous = index }
    }
}

/// Goes to the chapter before or after, and leans that way.
struct ChapterArrow: View {
    let isNext: Bool
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            withHapticFeedback {
                taps += 1
                action()
            }
        } label: {
            Image(systemName: isNext ? "chevron.right" : "chevron.left")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.tint)
                .nudges(from: CGSize(width: isNext ? 6 : -6, height: 0), trigger: taps)
                .frame(width: 44, height: 44)
                .background(Color.quietFill, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityShowsLargeContentViewer { Label(name, systemImage: isNext ? "chevron.right" : "chevron.left") }
        .accessibilityIdentifier(isNext
            ? AccessibilityIdentifiers.Player.nextChapterButton
            : AccessibilityIdentifiers.Player.previousChapterButton)
    }

    private var name: String {
        isNext
            ? NSLocalizedString("Next Chapter", comment: "Next chapter accessibility label")
            : NSLocalizedString("Previous Chapter", comment: "Previous chapter accessibility label")
    }
}
