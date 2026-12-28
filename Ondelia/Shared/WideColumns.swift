import SwiftUI

/// The measures of a wide window's two columns, on iPad and Mac.
enum WideLayout {
    /// Below this, a second column would be too narrow to read: the usual single one.
    static let minimumWidth: CGFloat = 640
    static let margin: CGFloat = 28
    /// How far a column that scrolls goes past its sides: it would cut the shadow of a cover there.
    static let bleed: CGFloat = 24

    /// The left column: its full width in a large window, about a third of a smaller one.
    static func leading(_ full: CGFloat, in width: CGFloat) -> CGFloat {
        min(full, (width * 0.34).rounded())
    }

    static func spacing(_ full: CGFloat, in width: CGFloat) -> CGFloat {
        min(full, (width * 0.045).rounded())
    }

    /// See `EnvironmentValues.isShortScreen`.
    static func isShort(width: CGFloat, height: CGFloat) -> Bool {
        width < minimumWidth && height < width * 1.6
    }
}

extension EnvironmentValues {
    /// A phone's layout on a screen hardly taller than wide, iPhone Duo closed above all: a cover goes
    /// beside its title there, not over it. Set once by the tab view.
    @Entry var isShortScreen = false
}

extension GeometryProxy {
    /// Safe areas included: the keyboard takes its room from the bottom one.
    var isShortScreen: Bool {
        WideLayout.isShort(
            width: size.width + safeAreaInsets.leading + safeAreaInsets.trailing,
            height: size.height + safeAreaInsets.top + safeAreaInsets.bottom
        )
    }
}

/// Two columns that scroll apart: what the screen is about on the left, what it lists on the
/// right. `narrow` on a phone, and in a window with no room for both.
struct WideColumns<Primary: View, Secondary: View, Narrow: View>: View {
    /// The left column's width in a large window.
    let leading: CGFloat
    var spacing: CGFloat = 40
    // Closures, as in `FoldSplit`: only the layout shown is built. The left one is told its width.
    @ViewBuilder let primary: (CGFloat) -> Primary
    @ViewBuilder let secondary: () -> Secondary
    @ViewBuilder let narrow: () -> Narrow
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let leading = WideLayout.leading(leading, in: width)
            if horizontalSizeClass == .regular, width >= WideLayout.minimumWidth {
                HStack(alignment: .top, spacing: WideLayout.spacing(spacing, in: width)) {
                    primary(leading)
                        .frame(width: leading)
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

extension EnvironmentValues {
    /// The window's own inset, over the tabs.
    @Entry var windowTop: CGFloat = 0
    /// What a tab counts for iPad's bar of tabs at the top, when it does.
    @Entry var tabsInset: CGFloat = 0
}

extension View {
    /// For a page that has a title and buttons of its own: nothing else goes in its bar.
    func hidesNavigationBar(_ isHidden: Bool = true) -> some View { modifier(HiddenNavigationBar(isHidden: isHidden)) }
}

/// Under iPad's bar of tabs it stays, empty: with it hidden, iPadOS lost count of the tabs on the way Back to the
/// page, which went under them. The two share a line, but once the iPad has been turned iPadOS counts both.
private struct HiddenNavigationBar: ViewModifier {
    let isHidden: Bool
    @Environment(\.tabBarPlacement) private var placement
    @Environment(\.tabsInset) private var tabsInset

    func body(content: Content) -> some View {
        content
            .background { PageInset(top: isHidden ? -tabsInset : 0).accessibilityHidden(true) }
            .toolbar(isHidden && placement != .topBar ? .hidden : .visible, for: .navigationBar)
            .toolbar(removing: isHidden ? .title : nil)
    }
}

/// Adds to the safe area of the page it is in. From SwiftUI, what scrolls would still go by iPadOS's count.
private struct PageInset: UIViewControllerRepresentable {
    let top: CGFloat

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) { controller.top = top }

    final class Controller: UIViewController {
        var top: CGFloat = 0 { didSet { apply() } }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        private func apply() {
            guard let parent, parent.additionalSafeAreaInsets.top != top else { return }
            parent.additionalSafeAreaInsets.top = top
        }
    }
}
