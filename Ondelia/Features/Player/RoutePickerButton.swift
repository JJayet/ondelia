import AVKit
import SwiftUI

/// The system's AirPlay button: which speaker or headphones play the audiobook.
struct RoutePickerButton: View {
    /// The glyph alone, in a row of others like it.
    var isBare = false

    var body: some View {
        RoutePicker(activeTint: UIColor(ThemeManager.shared.accentColor.color))
            .frame(width: isBare ? 48 : 38, height: isBare ? 48 : 38)
            .glassEffect(isBare ? .identity : .regular, in: Circle())
    }
}

private struct RoutePicker: UIViewRepresentable {
    let activeTint: UIColor

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.prioritizesVideoDevices = false
        // The player's room is dark whatever the theme.
        view.tintColor = .white
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.activeTintColor = activeTint
    }
}
