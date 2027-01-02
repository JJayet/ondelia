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
            RowOrColumn(alignment: .firstTextBaseline, spacing: 14, columnSpacing: 2) {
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
                    .foregroundStyle(Color.quietText)
                }
            }

            Spacer(minLength: 0)

            if selecting {
                Button { withHapticFeedback { endSelecting() } } label: {
                    Text(NSLocalizedString("Cancel", comment: "Cancel button"))
                        .glassPill(height: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Menu { bulkMenuItems(shelfBooks) } label: {
                    Text(String(
                        format: NSLocalizedString("%d selected", comment: "Selection count in the library toolbar"),
                        selectedIDs.count
                    ))
                    .glassPill(height: 44, tinted: true)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            } else {
                if !showsServer { selectButton.disabled(shelfBooks.isEmpty) }

                Group {
                    serverUnreachableButton
                    hardcoverSignInButton
                }
                .buttonStyle(RoundGlassStyle())

                if showsLibrarianButton { librarianButton }

                ImportMenu {
                    showingImporter = true
                } onAudiobookShelf: {
                    source = .audiobookShelf
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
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
                .buttonStyle(RoundGlassStyle())
        } else {
            Button(action: select) {
                Text(title).glassPill(height: 44).contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

/// A symbol on its own round glass, all of which answers.
private struct RoundGlassStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 44, height: 44)
            .contentShape(Circle())
            .glassEffect(.regular.interactive(), in: Circle())
            .opacity(isEnabled ? 1 : 0.4)
    }
}
