import SwiftUI

/// The Librarian's mark (design 16): a lit sphere in the accent colour that breathes, faster
/// while it thinks.
struct LibraireOrb: View {
    var size: CGFloat = 30
    var busy = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let accent = ThemeManager.shared.accentColor.color
        ZStack {
            Circle()
                .fill(accent)
                .frame(width: size + 14, height: size + 14)
                .blur(radius: 9)
                .phaseAnimator(reduceMotion ? [false] : [false, true]) { glow, lit in
                    glow.opacity(lit ? 0.85 : 0.5).scaleEffect(lit ? 1.06 : 1)
                } animation: { _ in
                    .easeInOut(duration: busy ? 0.4 : 1.8)
                }
            Circle()
                .fill(RadialGradient(
                    colors: [.white, accent, Color(red: 0.56, green: 0.42, blue: 1)],
                    center: UnitPoint(x: 0.34, y: 0.3),
                    startRadius: 0,
                    endRadius: size
                ))
                .frame(width: size, height: size)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Chips that wrap onto as many rows as they need.
struct ChipFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            let gap = rows[rows.count - 1].indices.isEmpty ? 0 : spacing
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += gap + size.width
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

/// A pick's cover, from the Library or the server.
struct LibraireCover: View {
    let candidate: Recommender.Candidate
    var side: CGFloat
    var cornerRadius: CGFloat = 12

    var body: some View {
        switch candidate.source {
        case .book(let book): CoverArtView(audiobook: book, size: side, cornerRadius: cornerRadius)
        case .server(let item): AudiobookShelfCover(item: item.id, title: item.title, size: side, cornerRadius: cornerRadius)
        }
    }
}

/// A cover the thread remembers by id: a Library book's UUID, or else a server item's.
struct LibraireSavedCover: View {
    let book: LibraireThread.Book
    var side: CGFloat
    var cornerRadius: CGFloat = 10

    var body: some View {
        if let local = Libraire.libraryBook(book.id) {
            CoverArtView(audiobook: local, size: side, cornerRadius: cornerRadius)
        } else {
            AudiobookShelfCover(item: book.id, title: book.title, size: side, cornerRadius: cornerRadius)
        }
    }
}

@MainActor
enum Libraire {
    /// Plays a pick and opens the player, as a tap in the Library does.
    static func play(_ candidate: Recommender.Candidate, router: PlayerRouter?) {
        let start: @MainActor (AudiobookModel) -> Void = { book in
            withHapticFeedback(.medium) {}
            GlobalAudioManager.shared.loadAudiobook(book)
            GlobalAudioManager.shared.startPlaybackAfterOpeningBook()
            router?.present(book)
        }
        switch candidate.source {
        case .book(let book): start(book)
        case .server(let item): AudiobookShelfService.shared.open(item, local: nil, with: start)
        }
    }

    /// The Library book a thread entry names, by its UUID or the server item it joined as.
    static func libraryBook(_ id: String) -> AudiobookModel? {
        if let uuid = UUID(uuidString: id) {
            return AudiobookManager.shared.audiobooks.first { $0.id == uuid }
        }
        return AudiobookShelfService.shared.libraryBooks[id]
    }

    /// The model's text as shown: emphasis marks it adds despite being told not to, gone.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: #"[*_]{1,2}([^*_]+)[*_]{1,2}"#, with: "$1", options: .regularExpression)
    }

    /// The Librarian's line, cut at a sentence end when the model runs on past its 25 words.
    static func headline(_ text: String) -> String {
        let line = plain(text)
        guard line.count > 180 else { return line }
        let cut = line.prefix(180)
        if let end = cut.lastIndex(where: { ".!?…".contains($0) }) { return String(line[...end]) }
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }

    /// "Monday · 21:40", or "Today · 21:40".
    static func when(_ date: Date) -> String {
        let day = Calendar.current.isDateInToday(date)
            ? NSLocalizedString("Today", comment: "Recommendations thread: an entry from today")
            : date.formatted(.dateTime.weekday(.wide)).capitalized
        return "\(day) · \(date.formatted(date: .omitted, time: .shortened))"
    }
}
