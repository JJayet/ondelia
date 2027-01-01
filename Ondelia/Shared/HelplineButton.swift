import SwiftUI

/// Under the answer to a listener in distress: calls the number it gives. Nothing where it gives none.
struct HelplineButton: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let helpline = Distress.helpline() {
            Button {
                withHapticFeedback { openURL(helpline) }
            } label: {
                Label(
                    NSLocalizedString("Call 3114", comment: "In France, to a listener in distress: call the suicide prevention line"),
                    systemImage: "phone.fill"
                )
            }
            .buttonStyle(.capsule(height: 52))
        }
    }
}
