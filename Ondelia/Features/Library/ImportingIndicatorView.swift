import SwiftUI

struct ImportingIndicatorView: View {
    let manager: AudiobookManager
    init(manager: AudiobookManager) { self.manager = manager }
    init() { self.manager = AudiobookManager.shared }

    var body: some View {
        let progress = manager.importProgress
        HStack(spacing: 12) {
            Image(systemName: "tray.and.arrow.down.fill")
                .scaledSymbol(17)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(NSLocalizedString("Importing…", comment: "Importing audiobook status"))
                    .font(.subheadline)
                    .foregroundStyle(Color.primaryText)
                if let name = progress?.fileName {
                    Text(name)
                        .font(.caption)
                        .foregroundStyle(Color.quietText)
                        .wrapsWhenLarge()
                }
                if let progress, progress.total > 1 {
                    Text(verbatim: "\(min(progress.completed + 1, progress.total))/\(progress.total)")
                        .font(.caption2)
                        .foregroundStyle(Color.quietText)
                }
                // Determinate while the file copies, the one step long enough to measure;
                // indeterminate for the metadata and chapter reads around it.
                if let copied = progress?.copied {
                    ProgressLine(value: copied, height: 3)
                        .padding(.top, 4)
                } else {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .controlSize(.mini)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding()
        .card(cornerRadius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityValue(progress?.copied?.formatted(.percent.precision(.fractionLength(0))) ?? "")
    }
}
