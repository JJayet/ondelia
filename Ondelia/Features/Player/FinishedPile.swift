import LibraryModels
import SwiftUI

/// The year's finished audiobooks at the top of the screen, which this one joins.
struct FinishedPile: View {
    let book: AudiobookModel
    let count: Int
    let isShown: Bool

    /// The two before it that the Library still has.
    private var earlier: [AudiobookModel] {
        let library = AudiobookManager.shared.audiobooks
        var ids: [UUID] = []
        for finish in ReadingStatistics.shared.stats.finishes.reversed() where finish.bookID != book.id && !ids.contains(finish.bookID) {
            ids.append(finish.bookID)
        }
        return Array(ids.lazy.compactMap { id in library.first { $0.id == id } }.prefix(2))
    }

    var body: some View {
        // The covers of the pile, and the place of the one coming, are 50 left of the middle: see `FinishView`.
        ZStack {
            ForEach(Array(earlier.enumerated()), id: \.element.id) { index, book in
                CoverArtView(audiobook: book, size: 38, cornerRadius: 8, shadowOpacity: 0.3)
                    .rotationEffect(.degrees(index == 0 ? -5 : -10))
                    .offset(x: index == 0 ? -65 : -79)
                    .zIndex(index == 0 ? 1 : 0)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "\(count)")
                    .scaledFont(21, weight: .bold)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .nudges(scale: 1.35, trigger: count)
                Text(label).scaledFont(13).opacity(0.82)
            }
            .lineLimit(1)
            .fixedSize()
            .frame(width: 160, alignment: .leading)
            .offset(x: 58)
        }
        .frame(height: 42)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .opacity(isShown ? 1 : 0)
        .offset(y: isShown ? 0 : -26)
        .accessibilityElement(children: .combine)
        .accessibilityHidden(!isShown)
    }

    private var label: String {
        String(
            format: count == 1
                ? NSLocalizedString("finished in %@", comment: "End of an audiobook, under 1: the argument is a year")
                : NSLocalizedString("books finished in %@", comment: "End of an audiobook, under how many: the argument is a year"),
            Date.now.formatted(.dateTime.year())
        )
    }
}

/// A check that draws itself in a circle.
struct FinishedMark: View {
    @State private var drawn: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Check()
            .trim(from: 0, to: reduceMotion ? 1 : drawn)
            .stroke(Color.onAccent, style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round))
            .frame(width: 18, height: 13)
            .frame(width: 52, height: 52)
            .background(.tint, in: Circle())
            .onAppear { withAnimation(.easeOut(duration: 0.42).delay(0.45)) { drawn = 1 } }
            .accessibilityHidden(true)
    }

    private struct Check: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.52))
                path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            }
        }
    }
}
