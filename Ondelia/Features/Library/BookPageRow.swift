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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    if !value.isEmpty { HStack(spacing: 12) { answer } }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                name
                Spacer(minLength: 0)
                answer
            }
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

    private var name: some View { Text(title).scaledFont(16, weight: .semibold).wrapsWhenLarge() }

    @ViewBuilder
    private var answer: some View {
        if needsAttention { Circle().fill(Color.hardcoverAmber).frame(width: 7, height: 7).accessibilityHidden(true) }
        Text(value)
            .scaledFont(15, weight: needsAttention ? .semibold : .regular)
            .monospacedDigit()
            .foregroundStyle(needsAttention ? AnyShapeStyle(Color.hardcoverAmber) : valueStyle)
            .wrapsWhenLarge()
    }
}

/// A fact about the audiobook, under the rows and quieter than them: what it is dim, the answer
/// plain.
struct BookDetailLine: View {
    let title: String
    let value: String
    var action: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let action {
            Button { withHapticFeedback { action() } } label: { line.frame(minHeight: 44) }
                .buttonStyle(.plain)
        } else {
            line.accessibilityElement(children: .combine)
        }
    }

    private var line: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        return RowOrColumn(alignment: .firstTextBaseline, spacing: 16, columnSpacing: 2) {
            Text(title)
                .foregroundStyle(Color.quietText)
                .multilineTextAlignment(.leading)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(value).multilineTextAlignment(isLarge ? .leading : .trailing)
                if action != nil { RowChevron() }
            }
            .frame(maxWidth: .infinity, alignment: isLarge ? .leading : .trailing)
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
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -6)
        .allowsHitTesting(narrators.count > 1)
        // With one narrator there is nothing to spell out.
        .accessibilityRemoveTraits(narrators.count > 1 ? [] : .isButton)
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
                            ? NSLocalizedString("Show Less", comment: "Book page: fold the summary")
                            : NSLocalizedString("Read More", comment: "Book page: unfold the summary"))
                            .scaledFont(14, weight: .semibold)
                            .accentText()
                    }
                    .buttonStyle(.text)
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
