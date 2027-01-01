import LibraryModels
import SwiftUI

extension Color {
    /// Something to link on Hardcover: worth a look, not an error.
    static let hardcoverAmber = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.769, blue: 0.42, alpha: 1)
            : UIColor(red: 0.541, green: 0.353, blue: 0, alpha: 1)
    })
}

/// One line of an audiobook's or a collection's page: a name, its value, and a hairline under
/// both. With an action it is a button and carries a chevron, or the symbol given.
struct BookPageRow: View {
    let title: String
    var value = ""
    var valueStyle = AnyShapeStyle(Color.quietText)
    var symbol: String?
    var symbolStyle = AnyShapeStyle(.tint)
    /// Something is left to do: the value in amber, behind a dot.
    var needsAttention = false
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button { withHapticFeedback { action() } } label: { row }
                .buttonStyle(.plain)
        } else {
            row.accessibilityElement(children: .combine)
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            Text(title)
                .scaledFont(16, weight: .semibold)
                .lineLimit(1)
            Spacer(minLength: 0)
            if needsAttention { Circle().fill(Color.hardcoverAmber).frame(width: 7, height: 7).accessibilityHidden(true) }
            Text(value)
                .scaledFont(15, weight: needsAttention ? .semibold : .regular)
                .monospacedDigit()
                .foregroundStyle(needsAttention ? AnyShapeStyle(Color.hardcoverAmber) : valueStyle)
                .lineLimit(1)
            if let symbol {
                Image(systemName: symbol)
                    .scaledSymbol(17, weight: .semibold)
                    .foregroundStyle(symbolStyle)
            } else if action != nil {
                RowChevron()
            }
        }
        .frame(minHeight: 54)
        .overlay(alignment: .bottom) { RowHairline() }
        .contentShape(Rectangle())
    }
}

/// A fact about the audiobook, under the rows and quieter than them: what it is dim, the answer
/// plain.
struct BookDetailLine: View {
    let title: String
    let value: String
    var action: (() -> Void)?

    var body: some View {
        if let action {
            Button { withHapticFeedback { action() } } label: { line.frame(minHeight: 44) }
                .buttonStyle(.plain)
        } else {
            line.accessibilityElement(children: .combine)
        }
    }

    private var line: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(title).foregroundStyle(Color.quietText)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(value).multilineTextAlignment(.trailing)
                if action != nil { RowChevron() }
            }
        }
        .scaledFont(14)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .scaledSymbol(13, weight: .semibold)
            .foregroundStyle(Color.quietText)
            .accessibilityHidden(true)
    }
}

/// Under each row of those pages.
struct RowHairline: View {
    var body: some View { Rectangle().fill(Color.hairline).frame(height: 0.5) }
}

extension Color {
    /// Done, linked, on this device: dark enough on a light page to be read.
    static let okGreen = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.494, green: 0.886, blue: 0.627, alpha: 1)
            : UIColor(red: 0.11, green: 0.451, blue: 0.251, alpha: 1)
    })

    /// Deletes, unlinks, takes out: the system's red is too light to be read on a tinted sheet.
    static let deleteRed = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1, green: 0.604, blue: 0.565, alpha: 1)
            : UIColor(red: 0.702, green: 0.149, blue: 0.118, alpha: 1)
    })
}

/// "Matt Dinniman · narrated by Jeff Hays + 15"; a tap spells out everyone.
struct BookCreditsLine: View {
    let audiobook: AudiobookModel
    var alignment = HorizontalAlignment.center
    @State private var isExpanded = false

    var body: some View {
        let narrators = audiobook.narrators
        let author = audiobook.author ?? AudiobookModel.unknownAuthor
        Button {
            withHapticFeedback { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }
        } label: {
            Group {
                if isExpanded {
                    VStack(alignment: alignment, spacing: 4) {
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
                        Text("\(line) \(Text(verbatim: "+ \(narrators.count - 1)").foregroundStyle(Color.chosenAccent).fontWeight(.semibold))")
                    } else {
                        line
                    }
                } else {
                    Text(author)
                }
            }
            .scaledFont(14)
            .foregroundStyle(Color.quietText)
            .multilineTextAlignment(alignment == .leading ? .leading : .center)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(narrators.count > 1)
    }
}

/// The blurb: three lines, and all of it at a tap. Whole where there is room for it.
struct BookSummaryView: View {
    let text: String
    var isClamped = true
    var size: CGFloat = 14.5
    @State private var isExpanded = false

    var body: some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                    .scaledFont(size)
                    .lineSpacing(4)
                    .foregroundStyle(Color.quietText)
                    .lineLimit(isClamped && !isExpanded ? 3 : nil)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: toggle)
                    .allowsHitTesting(isFoldable)
                // shortcut: offered from a length, not from what was cut off; measure the text
                // if a blurb just over three lines shows a button that adds nothing.
                if isFoldable {
                    Button(action: toggle) {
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

    private var isFoldable: Bool { isClamped && text.count > 130 }

    private func toggle() {
        withHapticFeedback { withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() } }
    }
}

/// What can be done to an audiobook, as a sheet with room for the words (design 18c). An action
/// that opens a screen of its own waits for this one to be gone: one sheet at a time.
struct BookOptionsSheet: View {
    let audiobook: AudiobookModel
    /// What removing the download would free.
    var downloadBytes: Int64?
    let actions: BookActions
    @Binding var pending: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                subtitle: audiobook.title, closeIdentifier: AccessibilityIdentifiers.Library.optionsCloseButton
            ) {
                Text(NSLocalizedString("Options", comment: "Book page: the sheet with everything to do to an audiobook"))
                    .scaledFont(20, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
            }
            ScrollView {
                VStack(spacing: 0) {
                    BookActionsMenu(audiobook: audiobook, actions: deferred, downloadBytes: downloadBytes)
                }
                .buttonStyle(BookOptionStyle { dismiss() })
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .presentationDetents([.medium, .large])
        .tintedSheet()
    }

    private var deferred: BookActions {
        BookActions(
            edit: { book in pending = { actions.edit(book) } },
            linkHardcover: { book in pending = { actions.linkHardcover(book) } },
            addToCollection: { book in pending = { actions.addToCollection(book) } },
            linkServer: { book in pending = { actions.linkServer(book) } },
            reset: { book in pending = { actions.reset(book) } },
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
                .labelStyle(BookOptionLabelStyle())
                .scaledFont(16.5, weight: .medium)
                .foregroundStyle(configuration.role == .destructive ? AnyShapeStyle(Color.deleteRed) : AnyShapeStyle(.primary))
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The symbols in a column of their own, whatever their widths.
private struct BookOptionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.icon.frame(width: 26)
            configuration.title.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
