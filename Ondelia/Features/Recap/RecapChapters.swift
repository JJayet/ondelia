import LibraryModels
import SwiftUI

/// A few lines on each chapter heard, the last one first, each a tap away from being heard again.
struct RecapChapters: View {
    let audiobook: AudiobookModel
    let margin: CGFloat
    /// The chapter to show, by its number.
    let target: Int?
    let onListen: (RecapChapter) -> Void

    @State private var showsAll = false
    @State private var flashed: Int?
    @State private var retried: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let service = ChapterNotes.shared

    /// How many show before the listener asks for the others.
    private static let first = 6

    private struct Entry: Identifiable {
        let chapter: RecapChapter
        /// Empty when it could not be written.
        let text: String
        var id: Int { chapter.number }
    }

    private var entries: [Entry] {
        let notes = service.notes(for: audiobook.id)
        let fixes = service.fixes(for: audiobook.id)
        return ChapterNotes.heard(in: audiobook).reversed().compactMap { chapter in
            RecapPlan.note(on: chapter, in: notes).map { Entry(chapter: chapter, text: fixes.applied(to: $0.text)) }
        }
    }

    var body: some View {
        let entries = entries
        let isFurther = target.map { target in !entries.prefix(Self.first).contains { $0.id == target } } ?? false
        let isWhole = showsAll || isFurther
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    NotesToPrepare(audiobook: audiobook).padding(.bottom, 8)
                    ForEach(isWhole ? entries[...] : entries.prefix(Self.first)) { entry in
                        row(entry).id(entry.id)
                    }
                    if !isWhole, entries.count > Self.first, let last = entries.last {
                        Button(last.chapter.unit.backTo(last.id)) {
                            withHapticFeedback { withAnimation(.easeOut(duration: 0.25)) { showsAll = true } }
                        }
                        .buttonStyle(.capsule(.quiet, height: 48))
                        .padding(.top, 14)
                    }
                    if !entries.isEmpty { RecapFootnote().padding(.top, 16) }
                }
                .padding(.horizontal, margin)
                .padding(.top, 12)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .task(id: target) {
                guard let target else { return }
                proxy.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.28))
                try? await Task.sleep(for: .milliseconds(260))
                withAnimation(.easeOut(duration: 0.4)) { flashed = target }
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.easeIn(duration: 0.6)) { flashed = nil }
            }
        }
    }

    private func row(_ entry: Entry) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.chapter.unit.name(entry.id))
                    .scaledFont(13.5, weight: .semibold)
                    .accentText()
                Text(entry.chapter.title).scaledFont(17, weight: .bold).monospacedDigit()
                if entry.text.isEmpty { missing(entry.chapter) } else {
                    Text(entry.text)
                        .scaledFont(15.5)
                        .lineSpacing(3)
                        .foregroundStyle(.primary.opacity(0.88))
                        .padding(.top, 2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            // The one that was asked for, which only flashes otherwise.
            .accessibilityAddTraits(entry.id == target ? .isSelected : [])
            Button {
                withHapticFeedback { onListen(entry.chapter) }
            } label: {
                Image(systemName: "headphones")
                    .scaledSymbol(19, weight: .medium)
                    .foregroundStyle(.tint)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.trailing, -10)
            .accessibilityLabel(entry.chapter.unit.listenAgain(entry.id))
        }
        .padding(.vertical, 13)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.tint)
                .opacity(flashed == entry.id ? 0.2 : 0)
                .padding(.horizontal, -12)
                .padding(.vertical, 3)
        }
        .overlay(alignment: .bottom) { RowHairline() }
    }

    @ViewBuilder
    private func missing(_ chapter: RecapChapter) -> some View {
        if retried == chapter.number, service.isPreparing(audiobook.id) {
            Capsule()
                .fill(.primary.opacity(0.18))
                .frame(maxWidth: 230, minHeight: 13, maxHeight: 13)
                .phaseAnimator(reduceMotion ? [1] : [1, 0.45]) { bar, opacity in bar.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.8) }
                .padding(.vertical, 12)
                .accessibilityLabel(NSLocalizedString("Being written", comment: "Accessibility: a note on a chapter"))
        } else {
            HStack(spacing: 14) {
                Text(NSLocalizedString("Not summed up yet.", comment: "Chapter notes: it could not be written")).foregroundStyle(Color.quietText)
                if service.canWrite, service.audio(audiobook) != nil {
                    Button {
                        withHapticFeedback {
                            retried = chapter.number
                            service.retry(chapter, of: audiobook)
                        }
                    } label: {
                        Text(NSLocalizedString("Try Again", comment: "Retry button"))
                            .fontWeight(.semibold)
                            .accentText()
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .scaledFont(15.5)
        }
    }
}
