import SwiftUI

/// The Library's background while the store opens, and what it is doing once that takes a while.
struct StartingView: View {
    @State private var isLong = false

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.2)
                .progressViewStyle(.circular)
            Text(NSLocalizedString("Starting up…", comment: "App startup loading message"))
                .font(.subheadline)
                .foregroundStyle(Color.quietText)
        }
        .opacity(isLong ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PageBackground())
        .preferredColorScheme(ThemeManager.shared.currentTheme.colorScheme)
        .tint(ThemeManager.shared.accentColor.color)
        .task {
            try? await Task.sleep(for: .seconds(0.7))
            withAnimation { isLong = true }
        }
    }
}
