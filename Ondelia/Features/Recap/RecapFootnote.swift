import SwiftUI

/// The small print under what was written about the story: `text`, then who wrote it and what that is worth.
struct RecapFootnote: View {
    var text: String?

    var body: some View {
        Text([text, Self.caution].compactMap(\.self).joined(separator: " "))
            .scaledFont(14)
            .foregroundStyle(Color.quietText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private static var caution: String {
        NSLocalizedString("Written by AI, which can make mistakes.", comment: "The story so far: under its plotlines, its characters, its chapters")
    }
}
