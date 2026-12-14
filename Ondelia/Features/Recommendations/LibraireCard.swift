import SwiftUI

/// The persona's card in the Library, under Continue Reading (design 16d). The Library shows
/// it only when there would be picks; a tap opens the persona's screen.
struct LibraireCard: View {
    /// The book in progress, to say "after it".
    let resumeTitle: String?
    let action: () -> Void

    @AppStorage(Recommender.Persona.key) private var persona: Recommender.Persona = .ondine
    private let thread = LibraireThread.shared

    var body: some View {
        let accent = ThemeManager.shared.accentColor.color
        Button(action: action) {
            HStack(spacing: 14) {
                LibraireOrb(size: 34)
                VStack(alignment: .leading, spacing: 3) {
                    Text(persona.name.uppercased())
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(1.4)
                        .foregroundStyle(.tint)
                    Text(headline)
                        .font(.system(size: 17, weight: .semibold))
                        .lineLimit(2)
                    if let lastIdea {
                        Text(lastIdea)
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                covers
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(
                LinearGradient(colors: [accent.opacity(0.14), Color(red: 0.56, green: 0.42, blue: 1).opacity(0.1)], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .glassCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityIdentifiers.Library.libraireCard)
    }

    private var headline: String {
        guard let resumeTitle else {
            return NSLocalizedString("I have an idea for what's next.", comment: "Recommendations card in the Library, nothing in progress")
        }
        return String(format: NSLocalizedString("After %@, I have an idea.", comment: "Recommendations card in the Library: the book in progress"), resumeTitle)
    }

    /// The last pick and how many came with it, from the thread.
    private var lastIdea: String? {
        guard let books = thread.entries.last?.books, let first = books.first else { return nil }
        switch books.count {
        case 1: return first.title
        case 2: return String(format: NSLocalizedString("%@ · and one more idea", comment: "Recommendations card: the last pick, and one more"), first.title)
        default: return String(format: NSLocalizedString("%@ · and %d more ideas", comment: "Recommendations card: the last pick, and how many more"), first.title, books.count - 1)
        }
    }

    private var covers: some View {
        HStack(spacing: -16) {
            ForEach(Array((thread.entries.last?.books ?? []).prefix(3)), id: \.id) { book in
                LibraireSavedCover(book: book, side: 40, cornerRadius: 7)
                    .shadow(color: .black.opacity(0.4), radius: 4, x: 2)
            }
        }
        .accessibilityHidden(true)
    }
}
