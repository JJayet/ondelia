import LibraryModels
import SwiftUI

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

private struct BookOptionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        BookOptionLabel(icon: configuration.icon, title: configuration.title)
    }
}

/// The symbols in a column of their own, whatever their widths.
private struct BookOptionLabel<Icon: View, Title: View>: View {
    let icon: Icon
    let title: Title
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 26

    var body: some View {
        HStack(spacing: 16) {
            icon.scaledSymbol(16.5, weight: .medium).frame(width: min(iconWidth, 47))
            title.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
