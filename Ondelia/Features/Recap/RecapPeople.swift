import LibraryModels
import SwiftUI

/// Who is in the story so far. A name unfolds on who they are, their last chapter, and a way to put the name right.
struct RecapPeople: View {
    let audiobook: AudiobookModel
    let margin: CGFloat
    let onQuestion: () -> Void
    let onListen: (RecapChapter) -> Void

    @State private var unfolded: String?
    @State private var failure: RecapFailure?
    @State private var isLooking = true
    /// Those that were there with the page do not come in one after another.
    @State private var isOpen = false
    private let service = ChapterNotes.shared

    private var people: [RecapPerson] { service.people[audiobook.id] ?? [] }

    private var notes: [String] {
        let fixes = service.fixes(for: audiobook.id)
        return service.notes(for: audiobook.id).map { fixes.applied(to: $0.text) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                RecapQuestionButton(action: onQuestion).padding(.bottom, 10)
                ForEach(people) { person in
                    PersonRow(
                        person: person, audiobook: audiobook, isUnfolded: unfolded == person.name,
                        onTap: { unfolded = unfolded == person.name ? nil : person.name }, onRename: rename, onListen: onListen
                    )
                    .overlay(alignment: .bottom) { if person != people.last { RowHairline() } }
                    .arrives(when: isOpen)
                }
                if people.isEmpty {
                    if isLooking {
                        HStack(spacing: 12) {
                            LibrarianOrb(size: 18, breath: .thinking)
                            Text(NSLocalizedString("Going back over your chapters…", comment: "The story so far: a model is reading the notes"))
                        }
                        .scaledFont(17)
                        .foregroundStyle(Color.quietText)
                        .padding(.vertical, 14)
                    } else {
                        Text(failure?.message ?? NSLocalizedString(
                            "Nobody has a name in the story yet.", comment: "The story so far: no characters were found"
                        ))
                        .scaledFont(17)
                        .foregroundStyle(Color.quietText)
                        .padding(.vertical, 14)
                    }
                } else {
                    RecapFootnote(text: NSLocalizedString(
                        "Names are written as they sound. One you correct is corrected everywhere, the transcript included.",
                        comment: "The story so far: under the characters"
                    ))
                    .padding(.top, 14)
                    RecapNameFixer(audiobookID: audiobook.id, notes: notes)
                }
            }
            .padding(.horizontal, margin)
            .padding(.top, 12)
            .padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .task {
            isLooking = true
            do { try await service.meetPeople(of: audiobook) } catch { failure = error as? RecapFailure }
            isLooking = false
        }
        .onAppear { isOpen = true }
    }

    private func rename(_ heard: String, as written: String) {
        service.fix(heard, as: written, in: audiobook.id)
        unfolded = nil
    }
}

private struct PersonRow: View {
    let person: RecapPerson
    let audiobook: AudiobookModel
    let isUnfolded: Bool
    let onTap: () -> Void
    let onRename: (_ heard: String, _ written: String) -> Void
    let onListen: (RecapChapter) -> Void

    @State private var isCorrecting = false
    @State private var written = ""
    @FocusState private var isTyping: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var animation: Animation? { reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withHapticFeedback {
                    withAnimation(animation) {
                        isCorrecting = false
                        onTap()
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(person.name).scaledFont(18.5, weight: .bold)
                        if !person.role.isEmpty { Text(person.role).scaledFont(14.5).foregroundStyle(Color.quietText) }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .scaledSymbol(14, weight: .semibold)
                        .foregroundStyle(Color.quietText)
                        .rotationEffect(.degrees(isUnfolded ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.vertical, 10)
                .frame(minHeight: 68)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isUnfolded
                ? NSLocalizedString("Open", comment: "Accessibility: a row that is unfolded")
                : NSLocalizedString("Closed", comment: "Accessibility: a row that is folded"))
            if isUnfolded { details.transition(.opacity) }
        }
        .clipped()
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(person.about).scaledFont(16).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 22) { links }
                VStack(alignment: .leading, spacing: 0) { links }
            }
            if isCorrecting { correction.transition(.scale(scale: 0.95, anchor: .topLeading).combined(with: .opacity)) }
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var links: some View {
        if let number = person.lastChapter,
           let chapter = ChapterNotes.chapters(of: audiobook).first(where: { $0.number == number }) {
            link(chapter.unit.lastScene(number)) { onListen(chapter) }
        }
        if let name = person.properName, !isCorrecting {
            link(NSLocalizedString("Correct the Name", comment: "The story so far: a character's name was misheard")) {
                written = name
                withAnimation(animation) { isCorrecting = true }
                isTyping = true
            }
            .accessibilityIdentifier(AccessibilityIdentifiers.Recap.fixNameButton)
        }
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            withHapticFeedback { action() }
        } label: {
            Text(title)
                .scaledFont(14.5, weight: .semibold)
                .accentText()
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var correction: some View {
        let row = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return row {
            TextField(person.properName ?? person.name, text: $written)
                .scaledFont(16)
                .focused($isTyping)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(correct)
                .padding(.horizontal, 16)
                .frame(minHeight: 46)
                .background(.primary.opacity(0.08), in: Capsule())
                .accessibilityLabel(NSLocalizedString("The right name", comment: "The story so far: field to correct a character's name"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Recap.nameField)
            Button(NSLocalizedString("Correct", comment: "Chapter notes: put a name right everywhere"), action: correct)
                .buttonStyle(.capsule(height: 46))
                .fixedSize()
                .disabled(written.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.bottom, 6)
    }

    private func correct() {
        guard let heard = person.properName, !written.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        withHapticFeedback { withAnimation(animation) { onRename(heard, String(written.prefix(40))) } }
        isCorrecting = false
    }
}
