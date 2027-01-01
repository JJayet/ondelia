import LibraryModels
import SwiftUI

/// Once an audiobook is finished: what could not be said before, and where to go from there.
struct AfterTheBookView: View {
    let audiobook: AudiobookModel
    private let store = BookTidbits.shared

    static var title: String { NSLocalizedString("Now We Can Talk About It", comment: "Tidbits, once the audiobook is finished") }

    var body: some View {
        let characters = (store.tidbits(around: audiobook)?.characters ?? []).filter(\.hasSecrets)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    CoverArtView(audiobook: audiobook, size: 84, cornerRadius: 12)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(NSLocalizedString("Book finished", comment: "Tidbits: over the title of a finished audiobook"))
                            .foregroundStyle(Color.quietText)
                        Text(audiobook.title ?? AudiobookModel.unknownTitle).fontWeight(.semibold)
                    }
                    .scaledFont(14.5)
                    .accessibilityElement(children: .combine)
                }
                Text(Self.title)
                    .scaledFont(28, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 26)
                ForEach(characters) { character in
                    TidbitSecrets(character: character, audiobook: audiobook, isNamed: true)
                    TidbitCredit(article: character.article, lines: character.past)
                }
            }
            .frame(maxWidth: 592, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .background(BookBackdrop(audiobook: audiobook))
        .scrollContentBackground(.hidden)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
    }
}
