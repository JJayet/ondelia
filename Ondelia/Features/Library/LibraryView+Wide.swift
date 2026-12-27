import LibraryModels
import SwiftUI

// MARK: - Regular width (iPad, Mac, iPhone Duo open)
//
// A title row in place of the navigation bar.
extension LibraryView {
    var isWide: Bool { horizontalSizeClass == .regular }

    /// iPad and Mac: see `MainTabView`.
    var hasUpNextTab: Bool { isWide && !isFoldSplit }

    /// Title, count and the toolbar's buttons on one row, in place of the navigation bar.
    @ViewBuilder
    func wideHeader(_ shelfBooks: [AudiobookModel]) -> some View {
        HStack(alignment: .center, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                Text(screenTitle)
                    .scaledFont(34, weight: .bold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                // Half a screen beside the fold: the count would push the title onto two lines.
                if !isFoldSplit {
                    Text(String(
                        format: NSLocalizedString("%d books · %d on this device", comment: "Wide library subtitle"),
                        shelfBooks.count,
                        shelfBooks.count { audiobookManager.isOnDevice($0) }
                    ))
                    .scaledFont(15)
                    .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if selecting {
                Button(NSLocalizedString("Cancel", comment: "Cancel button")) {
                    withHapticFeedback { endSelecting() }
                }
                .buttonStyle(.plain)
                .glassPill(height: 34)

                Menu { bulkMenuItems(shelfBooks) } label: {
                    Text(String(
                        format: NSLocalizedString("%d selected", comment: "Selection count in the library toolbar"),
                        selectedIDs.count
                    ))
                    .glassPill(height: 34, tinted: true)
                }
                .buttonStyle(.plain)
            } else {
                if !showsServer {
                    selectButton
                        .buttonStyle(.plain)
                        .disabled(shelfBooks.isEmpty)
                }

                Group {
                    serverUnreachableButton
                    hardcoverSignInButton
                }
                .buttonStyle(.plain)
                .frame(width: 34, height: 34)
                .glassEffect(.regular, in: Circle())

                if showsLibrarianButton { librarianButton }

                ImportMenu {
                    showingImporter = true
                } onAudiobookShelf: {
                    source = .audiobookShelf
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 34, height: 34)
                        .glassEffect(.regular, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(NSLocalizedString("Import Audiobook", comment: "Import button accessibility label"))
                .accessibilityIdentifier(AccessibilityIdentifiers.Library.importButton)
            }
        }
        .padding(.horizontal, shelfMargin)
        .padding(.top, 18)
        .padding(.bottom, 4)
    }

    /// Beside the fold, a word would leave the title no room.
    @ViewBuilder
    private var selectButton: some View {
        let title = NSLocalizedString("Select", comment: "Enter library selection mode")
        let select = { withHapticFeedback { selecting = true } }
        if isFoldSplit {
            Button(title, systemImage: "checkmark.circle", action: select)
                .labelStyle(.iconOnly)
                .font(.system(size: 15, weight: .bold))
                .frame(width: 34, height: 34)
                .glassEffect(.regular, in: Circle())
        } else {
            Button(title, action: select).glassPill(height: 34)
        }
    }
}
