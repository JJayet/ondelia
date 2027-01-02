import LibraryModels
import SwiftUI

/// Links audiobooks to Hardcover one after the other: the match proposed, and why (design 19b).
struct LinkBooksView: View {
    /// As they were when the sheet opened: linking one must not shift the others.
    let books: [AudiobookModel]

    private enum Proposal {
        case searching, found(HardcoverMatch), nothing, failed(String)
    }

    @Environment(\.dismiss) private var dismiss
    private let service = HardcoverService.shared
    @State private var index = 0
    @State private var proposal = Proposal.searching
    @State private var isLinking = false
    /// The one the listener searches for. Kept apart from `audiobook`, which moves on as that page slides away.
    @State private var searched: AudiobookModel?
    @State private var attempt = 0

    private var audiobook: AudiobookModel? { books.indices.contains(index) ? books[index] : nil }

    var body: some View {
        NavigationStack {
            Group {
                if let audiobook { question(audiobook) } else { finished }
            }
            .padding(.horizontal, 20)
            .navigationDestination(item: $searched) { HardcoverBookPickerView(audiobook: $0, isPushed: true) }
            .onChange(of: searched) { old, new in
                guard new == nil else { return }
                if old?.hardcover != nil { next() } else { announce() }
            }
            .navigationTitle(NSLocalizedString("Books to Link", comment: "Sheet: link audiobooks to Hardcover one by one"))
            .navigationSubtitle(audiobook == nil ? "" : String(
                format: NSLocalizedString("%d of %d", comment: "Position in a count: chapter 51 of 75, book 1 of 3"),
                index + 1, books.count
            ))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
        }
        .presentationDetents([.fraction(0.62), .large])
        .tintedSheet()
        .task(id: "\(index).\(attempt)") { await search() }
    }

    private var finished: some View {
        ContentUnavailableView {
            Label(NSLocalizedString("All Done", comment: "Linking audiobooks: none left"), systemImage: "checkmark.circle")
        } actions: {
            Button(NSLocalizedString("Done", comment: "Done button")) { dismiss() }.foregroundStyle(Color.onAccent).buttonStyle(.borderedProminent)
        }
    }

    private func question(_ audiobook: AudiobookModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                label(NSLocalizedString("Your Book", comment: "Linking audiobooks: the one in the Library"))
                card(isMatch: false) {
                    CoverArtView(audiobook: audiobook, size: 66, cornerRadius: 9, shadowOpacity: 0)
                    lines(
                        audiobook.title ?? AudiobookModel.unknownTitle,
                        "\(audiobook.author ?? AudiobookModel.unknownAuthor) · \(audiobook.duration.hoursMinutesFormatted)"
                    )
                }
                label(NSLocalizedString("On Hardcover", comment: "Linking audiobooks: the match found")).padding(.top, 14)
                proposed
            }
        }
        .safeAreaInset(edge: .bottom) { answers(audiobook) }
    }

    @ViewBuilder
    private var proposed: some View {
        switch proposal {
        case .searching:
            card(isMatch: false) { ProgressView().frame(maxWidth: .infinity) }
        case .found(let match):
            card(isMatch: true) {
                HardcoverBookRow(title: match.hit.title, author: match.hit.author, artworkURL: match.hit.artworkURL, reason: match.reason)
            }
        case .nothing:
            card(isMatch: false) {
                lines(
                    NSLocalizedString("Nothing Found", comment: "Linking audiobooks: Hardcover has no match"),
                    NSLocalizedString("This book may not be there.", comment: "Linking audiobooks: Hardcover has no match")
                )
            }
        case .failed(let message):
            card(isMatch: false) { lines(NSLocalizedString("Search Failed", comment: "Hardcover search failure title"), message) }
        }
    }

    private func answers(_ audiobook: AudiobookModel) -> some View {
        VStack(spacing: 6) {
            switch proposal {
            case .searching:
                EmptyView()
            case .found(let match):
                mainButton(NSLocalizedString("That’s the One", comment: "Linking audiobooks: accept the match"), isTinted: true) {
                    link(match, to: audiobook)
                }
                .disabled(isLinking)
            case .nothing:
                mainButton(NSLocalizedString("Don’t Ask Again", comment: "Linking audiobooks: leave this one unlinked for good"), isTinted: false) {
                    HardcoverDeclined.shared.add(audiobook)
                    next()
                }
            case .failed:
                mainButton(NSLocalizedString("Try Again", comment: "Retry button"), isTinted: false) {
                    attempt += 1
                }
            }
            HStack {
                plainButton(NSLocalizedString("Search Myself", comment: "Linking audiobooks: open the search")) { searched = audiobook }
                plainButton(NSLocalizedString("Skip", comment: "Linking audiobooks: go to the next one")) { next() }
            }
            .disabled(isLinking)
        }
        .padding(.bottom, 8)
    }

    // MARK: Steps

    private func search() async {
        guard let audiobook else {
            AccessibilityNotification.Announcement(NSLocalizedString("All Done", comment: "Linking audiobooks: none left")).post()
            return
        }
        proposal = .searching
        do {
            let matches = try await service.matches(for: audiobook, searching: service.searchQuery(for: audiobook))
            guard !Task.isCancelled else { return }
            // One with nothing in common is not worth a yes or no.
            proposal = matches.first { $0.reason != nil }.map(Proposal.found) ?? .nothing
        } catch {
            guard !Task.isCancelled else { return }
            Log.hardcover.error("Search failed: \(error.localizedDescription)")
            proposal = .failed(error.localizedDescription)
        }
        announce()
    }

    /// Not over the listener's own search, which hides it: on their way back.
    private func announce() {
        guard let audiobook, searched == nil else { return }
        if case .searching = proposal { return }
        AccessibilityNotification.Announcement(spoken(proposal, for: audiobook)).post()
    }

    /// The whole question, as the audiobook it is about has changed too.
    private func spoken(_ proposal: Proposal, for audiobook: AudiobookModel) -> String {
        let answer: [String?] = switch proposal {
        case .searching: []
        case .found(let match): [match.hit.title, match.hit.author, match.reason]
        case .nothing: [NSLocalizedString("Nothing Found", comment: "Linking audiobooks: Hardcover has no match")]
        case .failed(let message): [NSLocalizedString("Search Failed", comment: "Hardcover search failure title"), message]
        }
        let title = audiobook.title ?? AudiobookModel.unknownTitle
        let place = NSLocalizedString("On Hardcover", comment: "Linking audiobooks: the match found")
        return ([title, place] + answer.compactMap { $0 }).joined(separator: ". ")
    }

    private func link(_ match: HardcoverMatch, to audiobook: AudiobookModel) {
        isLinking = true
        Task {
            await service.link(HardcoverLink(match.hit), to: audiobook)
            isLinking = false
            next()
        }
    }

    private func next() {
        proposal = .searching
        index += 1
    }

    // MARK: Pieces

    private func label(_ text: String) -> some View {
        Text(text).scaledFont(13.5).foregroundStyle(Color.quietText)
    }

    private func card(isMatch: Bool, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 14) { content() }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background(isMatch ? AnyShapeStyle(.tint.opacity(0.16)) : AnyShapeStyle(.primary.opacity(0.08)), in: .rect(cornerRadius: 20))
    }

    private func lines(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).scaledFont(16, weight: .semibold).lineLimit(2)
            Text(subtitle).scaledFont(13.5).foregroundStyle(Color.quietText).lineLimit(3)
        }
    }

    private func mainButton(_ title: String, isTinted: Bool, action: @escaping () -> Void) -> some View {
        Button { withHapticFeedback(.medium) { action() } } label: {
            Text(title)
                .scaledFont(16.5, weight: .semibold)
                .foregroundStyle(isTinted ? AnyShapeStyle(Color.onAccent) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(isTinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.16)), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func plainButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button { withHapticFeedback { action() } } label: {
            Text(title)
                .scaledFont(15, weight: .semibold)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
