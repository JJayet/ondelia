import SwiftUI

/// A row that becomes a column where the text is too large for its parts to share a line. With no `Spacer` inside:
/// in the column it would stretch downwards.
struct RowOrColumn<Content: View>: View {
    var alignment = VerticalAlignment.center
    var spacing: CGFloat = 12
    /// Between the parts, once one is above the other.
    var columnSpacing: CGFloat = 8
    /// The first text size of the column.
    var from = DynamicTypeSize.accessibility1
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize >= from
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: columnSpacing))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}
