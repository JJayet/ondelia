import LibraryModels
import SwiftUI

/// The questions the story has left open, then those it answered. One unfolds on how it moved, chapter after chapter.
struct RecapPlot: View {
    let audiobook: AudiobookModel
    let margin: CGFloat
    /// The one to open on.
    let target: Int?
    let onAsk: (String) -> Void
    let onChapter: (Int) -> Void

    @State private var unfolded: Int?
    @State private var failure: RecapFailure?
    @State private var isLooking = true
    /// Those that were there with the page do not come in one after another.
    @State private var isOpen = false
    private let service = ChapterNotes.shared

    var body: some View {
        // What moved last comes first.
        let plotlines = service.plotlines(of: audiobook).sorted { ($0.lastChapter, $1.id) > ($1.lastChapter, $0.id) }
        let (open, settled) = (plotlines.filter { !$0.isSettled }, plotlines.filter(\.isSettled))
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if isLooking, !plotlines.isEmpty { waiting }
                    section(NSLocalizedString("Still Open", comment: "Plotlines the story has not answered"), open)
                    section(NSLocalizedString("Answered", comment: "Plotlines the story has answered"), settled)
                        .padding(.top, open.isEmpty ? 0 : 26)
                    if plotlines.isEmpty {
                        if isLooking { waiting } else {
                            notice(failure?.message ?? NSLocalizedString(
                                "No plotline stands out yet. They come up as the story goes.", comment: "The story so far: none was found"
                            ))
                        }
                    } else {
                        Text(NSLocalizedString(
                            "An answer shows here only once you have heard it.", comment: "The story so far: under the plotlines"
                        ))
                        .scaledFont(14)
                        .foregroundStyle(.secondary)
                        .padding(.top, 16)
                    }
                }
                .padding(.horizontal, margin)
                .padding(.top, 12)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
            .task(id: target) {
                guard let target else { return }
                unfolded = target
                proxy.scrollTo(target, anchor: UnitPoint(x: 0.5, y: 0.1))
            }
        }
        .task {
            isLooking = true
            do { try await service.followPlot(of: audiobook) } catch { failure = error as? RecapFailure }
            isLooking = false
        }
        .onAppear { isOpen = true }
        .onDisappear {
            PassagePlayer.shared.stop()
            service.sawPlot(of: audiobook.id)
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ plotlines: [Plotline]) -> some View {
        if !plotlines.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .scaledFont(14.5, weight: .semibold)
                    .accentText()
                    .padding(.top, 6)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(plotlines) { plotline in
                    PlotlineRow(
                        plotline: plotline, audiobook: audiobook, isUnfolded: unfolded == plotline.id,
                        onTap: { unfolded = unfolded == plotline.id ? nil : plotline.id }, onAsk: onAsk, onChapter: onChapter
                    )
                    .overlay(alignment: .bottom) { if plotline != plotlines.last { RowHairline() } }
                    .arrives(when: isOpen)
                    .id(plotline.id)
                }
            }
        }
    }

    private var waiting: some View {
        HStack(spacing: 12) {
            LibrarianOrb(size: 18, breath: .thinking)
            notice(NSLocalizedString("Following the plotlines…", comment: "The story so far: a model is reading the notes"))
        }
        .padding(.vertical, 4)
    }

    private func notice(_ text: String) -> some View {
        Text(text).scaledFont(17).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.vertical, 10)
    }
}

private struct PlotlineRow: View {
    let plotline: Plotline
    let audiobook: AudiobookModel
    let isUnfolded: Bool
    let onTap: () -> Void
    let onAsk: (String) -> Void
    let onChapter: (Int) -> Void

    /// Where each step is told, by its chapter. Looked for once the row unfolds.
    @State private var places: [Int: TimeInterval] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let service = ChapterNotes.shared

    private var unit: RecapUnit { ChapterNotes.unit(of: audiobook) }
    private var isNew: Bool { plotline.steps.contains { service.isNew($0, of: audiobook.id) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withHapticFeedback { withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) { onTap() } }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plotline.title).scaledFont(18.5, weight: .bold)
                        if !isUnfolded, let step = plotline.steps.last { last(step).transition(.opacity) }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isUnfolded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 12)
                .frame(minHeight: 68)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isUnfolded
                ? NSLocalizedString("Open", comment: "Accessibility: a row that is unfolded")
                : NSLocalizedString("Closed", comment: "Accessibility: a row that is folded"))
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.plotline)
            if isUnfolded { details.transition(.opacity) }
        }
        .clipped()
    }

    /// Where it stands, under the question.
    private func last(_ step: Plotline.Step) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(step.text).scaledFont(15).foregroundStyle(.secondary).lineLimit(2)
            HStack(spacing: 7) {
                Text(unit.name(step.chapter)).foregroundStyle(.secondary)
                if isNew { NewMark() }
            }
            .scaledFont(13, weight: .medium)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(plotline.steps.enumerated()), id: \.element.chapter) { index, step in
                PlotStepRow(
                    step: step, name: unit.name(step.chapter), hint: unit.see(step.chapter), isFirst: index == 0,
                    isLast: index == plotline.steps.count - 1, isNew: service.isNew(step, of: audiobook.id)
                ) {
                    onChapter(step.chapter)
                } passage: {
                    if let start = places[step.chapter] { PassageButton(audiobook: audiobook, start: start, isCompact: true) }
                }
            }
            if !plotline.isSettled {
                Button {
                    withHapticFeedback {
                        onAsk(String(
                            format: NSLocalizedString(
                                "Where do things stand? %@", comment: "The story so far: a question about a plotline, which follows"
                            ),
                            plotline.title
                        ))
                    }
                } label: {
                    Text(NSLocalizedString("Ask About It", comment: "The story so far: a question about a plotline"))
                        .scaledFont(14.5, weight: .semibold)
                        .accentText()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 25)
            }
        }
        .padding(.bottom, 8)
        .task(id: plotline.steps.count) {
            for step in plotline.steps where places[step.chapter] == nil {
                let place = await service.place(of: "\(step.text) \(plotline.title)", in: step.chapter, of: audiobook)
                guard !Task.isCancelled else { return }
                places[step.chapter] = place
            }
        }
    }
}

/// One step on the line that joins them: a ring while the question is open, a tick once it is answered.
private struct PlotStepRow<Passage: View>: View {
    let step: Plotline.Step
    let name: String
    let hint: String
    let isFirst: Bool
    let isLast: Bool
    let isNew: Bool
    let onChapter: () -> Void
    @ViewBuilder let passage: Passage

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Rectangle().fill(.tint.opacity(isFirst ? 0 : 0.35)).frame(width: 1.5, height: 5)
                dot.frame(width: 13, height: 13)
                Rectangle().fill(.tint.opacity(isLast ? 0 : 0.35)).frame(width: 1.5)
            }
            .accessibilityHidden(true)
            Button {
                withHapticFeedback { onChapter() }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(name).accentText()
                        if isNew { NewMark() }
                    }
                    .scaledFont(13.5, weight: .semibold)
                    Text(step.text).scaledFont(16).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(hint)
            passage.padding(.top, -6).padding(.trailing, -9)
        }
        // The line is as tall as the words beside it.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var dot: some View {
        if step.isAnswer {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.tint)
        } else if isLast {
            Circle().strokeBorder(.tint, lineWidth: 2)
        } else {
            Circle().fill(.tint).padding(2.5)
        }
    }
}

/// Since the listener last looked.
private struct NewMark: View {
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(.tint).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(NSLocalizedString("New", comment: "The Librarian: over an offered book the listener does not have")).accentText()
        }
    }
}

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
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.secondary)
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
