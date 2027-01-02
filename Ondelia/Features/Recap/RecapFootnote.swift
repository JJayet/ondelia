import SwiftUI

/// The small print under what was written about the story.
struct RecapFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .scaledFont(14)
            .foregroundStyle(Color.quietText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
