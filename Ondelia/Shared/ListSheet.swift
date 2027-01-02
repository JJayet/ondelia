import SwiftUI

/// The top of the player's sheets (chapters and bookmarks, Up Next): what the list holds, a line
/// about it, and a round button to close, where iOS has it.
struct SheetHeader<Title: View>: View {
    var subtitle: String?
    let closeIdentifier: String
    @ViewBuilder let title: Title

    var body: some View {
        HStack(spacing: 12) {
            SheetCloseButton().accessibilityIdentifier(closeIdentifier)
            VStack(alignment: .leading, spacing: 3) {
                title
                if let subtitle {
                    Text(subtitle)
                        .scaledFont(13)
                        .foregroundStyle(Color.quietText)
                        .wrapsWhenLarge()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 16)
        .padding(.trailing, 24)
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

/// The round button that closes a sheet.
struct SheetCloseButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            withHapticFeedback { dismiss() }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("Close", comment: "Close button"))
    }
}

/// Over what a sheet keeps at its bottom while its list scrolls.
struct SheetHairline: View {
    var body: some View { Rectangle().fill(Color.hairline).frame(height: 0.5).padding(.horizontal, 12) }
}

extension View {
    /// A sheet on the listener's colour, lists included, rather than on the system's grey.
    func tintedSheet() -> some View {
        scrollContentBackground(.hidden).presentationBackground(Color.sheet)
    }

    /// The ground and the height the player's sheets share.
    func listSheet() -> some View {
        tintedSheet()
        .presentationDetents([.fraction(0.7), .large])
    }

    /// A row on that ground, with nothing around it.
    func listSheetRow() -> some View {
        listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 9, leading: 24, bottom: 9, trailing: 24))
    }
}
