import LibraryModels
import SwiftUI

/// The audiobook in the player, over what follows it in the sheet, filled as far as it has been heard.
/// A view of its own: it reads the position, and the list has no need to redraw with it.
struct PlayingRow: View {
    let audiobook: AudiobookModel

    var body: some View {
        RowOrColumn(spacing: 13) {
            CoverArtView(audiobook: audiobook, size: 54, cornerRadius: 11, shadowOpacity: 0)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(audiobook.title ?? AudiobookModel.unknownTitle).scaledFont(15.5, weight: .semibold)
                Text(audiobook.timeLeft.timeLeftLabel)
                    .scaledFont(13)
                    .monospacedDigit()
                    .foregroundStyle(Color.quietText)
            }
            .wrapsWhenLarge()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Color.calmFill
                    Rectangle()
                        .fill(.tint.opacity(0.22))
                        .frame(width: geometry.size.width * audiobook.latestProgress)
                }
            }
            .clipShape(.rect(cornerRadius: 18))
        }
        .accessibilityElement(children: .combine)
        .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 6, trailing: 12))
    }
}

/// On a Mac, a handle takes the focus and the arrow keys move its row.
struct ArrowKeys: ViewModifier {
    let move: (Int) -> Void

    func body(content: Content) -> some View {
        if Platform.isMac {
            content
                .focusable()
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    move(press.key == .upArrow ? -1 : 1)
                    return .handled
                }
        } else {
            content
        }
    }
}
