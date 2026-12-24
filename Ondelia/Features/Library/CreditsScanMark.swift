import LibraryModels
import SwiftUI

/// The small wand on a book that was scanned for its credits, here or on another device.
/// Quiet, inline with the meta line, beside `HardcoverLinkMark`; nothing for the other books.
struct CreditsScanMark: View {
    let audiobook: AudiobookModel
    var size: CGFloat = 10

    static func isShown(for audiobook: AudiobookModel) -> Bool {
        CreditsStore.shared.isScanned(audiobook.id, detectorVersion: CreditsDetector.version)
    }

    var body: some View {
        if Self.isShown(for: audiobook) {
            // The menu's own icon for the scan.
            Image(systemName: "wand.and.stars")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.tertiary)
                .accessibilityLabel(NSLocalizedString(
                    "Credits detection done",
                    comment: "Icon on a book that was scanned for its opening and closing credits"
                ))
        }
    }
}
