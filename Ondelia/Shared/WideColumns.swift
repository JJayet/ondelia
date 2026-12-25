import SwiftUI

/// The measures of a wide window's two columns, on iPad and Mac.
enum WideLayout {
    /// Below this, a second column would be too narrow to read: the usual single one.
    static let minimumWidth: CGFloat = 640
    static let margin: CGFloat = 28

    /// The left column: its full width in a large window, about a third of a smaller one.
    static func leading(_ full: CGFloat, in width: CGFloat) -> CGFloat {
        min(full, (width * 0.34).rounded())
    }

    static func spacing(_ full: CGFloat, in width: CGFloat) -> CGFloat {
        min(full, (width * 0.045).rounded())
    }
}

/// Two columns that scroll apart: what the screen is about on the left, what it lists on the
/// right. `narrow` on a phone, and in a window with no room for both.
struct WideColumns<Primary: View, Secondary: View, Narrow: View>: View {
    /// The left column's width in a large window.
    let leading: CGFloat
    var spacing: CGFloat = 40
    // Closures, as in `FoldSplit`: only the layout shown is built.
    @ViewBuilder let primary: () -> Primary
    @ViewBuilder let secondary: () -> Secondary
    @ViewBuilder let narrow: () -> Narrow
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            if horizontalSizeClass == .regular, width >= WideLayout.minimumWidth {
                HStack(alignment: .top, spacing: WideLayout.spacing(spacing, in: width)) {
                    primary()
                        .frame(width: WideLayout.leading(leading, in: width))
                    secondary()
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, WideLayout.margin)
            } else {
                narrow()
            }
        }
    }
}
