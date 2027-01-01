import LibraryModels
import SwiftUI

/// Under the story: what it leaves open, each a tap away from how it got there.
struct OpenPlotlines: View {
    let audiobook: AudiobookModel
    let onOpen: (Int) -> Void

    /// How many. The others are in their tab.
    private static let most = 3

    var body: some View {
        let open = ChapterNotes.shared.plotlines(of: audiobook).filter { !$0.isSettled }
            .sorted { ($0.lastChapter, $1.id) > ($1.lastChapter, $0.id) }.prefix(Self.most)
        if !open.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(NSLocalizedString("Still Open", comment: "Plotlines the story has not answered"))
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 2)
                ForEach(open) { plotline in
                    Button {
                        withHapticFeedback { onOpen(plotline.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Text(plotline.title)
                                .scaledFont(17, weight: .semibold)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.right")
                                .scaledSymbol(13, weight: .bold)
                                .foregroundStyle(Color.quietText)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 10)
                        .frame(minHeight: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .bottom) { if plotline.id != open.last?.id { RowHairline() } }
                }
            }
        }
    }
}
