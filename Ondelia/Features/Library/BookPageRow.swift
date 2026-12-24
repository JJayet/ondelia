import LibraryModels
import SwiftUI

extension Color {
    /// Something to link on Hardcover: worth a look, not an error.
    static let hardcoverAmber = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.77, blue: 0.42, alpha: 1)
            : UIColor(red: 0.62, green: 0.38, blue: 0, alpha: 1)
    })
}

/// One line of an audiobook's page: a name, its value, and a hairline under both. With an
/// action it is a button and carries a chevron, or the symbol given.
struct BookPageRow: View {
    let title: String
    let value: String
    var valueStyle = AnyShapeStyle(.secondary)
    var symbol = "chevron.right"
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button { withHapticFeedback { action() } } label: { row(symbol: symbol) }
                .buttonStyle(.plain)
        } else {
            row(symbol: nil).accessibilityElement(children: .combine)
        }
    }

    private func row(symbol: String?) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .scaledFont(15.5)
                .lineLimit(1)
                .layoutPriority(symbol == nil ? 1 : 0)
            Spacer(minLength: 8)
            Text(value)
                .scaledFont(15)
                .foregroundStyle(valueStyle)
                .lineLimit(1)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 50)
        .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.1)).frame(height: 0.5) }
        .contentShape(Rectangle())
    }
}

/// "Matt Dinniman · narrated by Jeff Hays + 15"; a tap spells out everyone.
struct BookCreditsLine: View {
    let audiobook: AudiobookModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isExpanded = false

    var body: some View {
        let narrators = audiobook.narrators
        let author = audiobook.author ?? AudiobookModel.unknownAuthor
        Button {
            withHapticFeedback { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }
        } label: {
            Group {
                if isExpanded {
                    VStack(spacing: 4) {
                        Text(String(format: NSLocalizedString("Written by %@", comment: "Book detail: author credit"), author))
                        Text(String(
                            format: NSLocalizedString("Narrated by %@", comment: "Book detail: narrator credit"),
                            narrators.formatted(.list(type: .and))
                        ))
                    }
                } else if let first = narrators.first {
                    let line = Text(String(
                        format: NSLocalizedString("%@ · narrated by %@", comment: "Author and narrator credit"), author, first
                    ))
                    if narrators.count > 1 {
                        Text("\(line) \(Text(verbatim: "+ \(narrators.count - 1)").foregroundStyle(AccentText.color(in: colorScheme)).fontWeight(.semibold))")
                    } else {
                        line
                    }
                } else {
                    Text(author)
                }
            }
            .scaledFont(14)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(narrators.count > 1)
    }
}

/// The blurb: whole before listening, three lines and "Read more" once started.
struct BookSummaryView: View {
    let text: String
    let isClamped: Bool
    @State private var isExpanded = false

    var body: some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .scaledFont(14.5)
                    .lineSpacing(4)
                    .foregroundStyle(.secondary)
                    .lineLimit(isClamped && !isExpanded ? 3 : nil)
                // shortcut: offered from a length, not from what was cut off; measure the text
                // if a blurb just over three lines shows a button that adds nothing.
                if isClamped, text.count > 130 {
                    Button {
                        withHapticFeedback { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }
                    } label: {
                        Text(isExpanded
                            ? NSLocalizedString("Show less", comment: "Book page: fold the summary")
                            : NSLocalizedString("Read more", comment: "Book page: unfold the summary"))
                            .scaledFont(14, weight: .semibold)
                            .accentText()
                            .frame(minHeight: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 16)
        }
    }
}

/// What can be done to an audiobook, as a sheet with room for the words (design 18c). An action
/// that opens a screen of its own waits for this one to be gone: one sheet at a time.
struct BookOptionsSheet: View {
    let audiobook: AudiobookModel
    let actions: BookActions
    @Binding var pending: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    BookActionsMenu(audiobook: audiobook, actions: deferred)
                }
                .buttonStyle(BookOptionStyle { dismiss() })
                .padding(.horizontal, 20)
            }
            .navigationTitle(NSLocalizedString("Options", comment: "Book page: the sheet with everything to do to an audiobook"))
            .navigationSubtitle(audiobook.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var deferred: BookActions {
        BookActions(
            edit: { book in pending = { actions.edit(book) } },
            linkHardcover: { book in pending = { actions.linkHardcover(book) } },
            addToCollection: { book in pending = { actions.addToCollection(book) } },
            linkServer: { book in pending = { actions.linkServer(book) } },
            delete: { book in pending = { actions.delete(book) } }
        )
    }
}

private struct BookOptionStyle: PrimitiveButtonStyle {
    let onDone: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        Button {
            withHapticFeedback { configuration.trigger() }
            onDone()
        } label: {
            configuration.label
                .scaledFont(16)
                .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
