import UIKit

/// The app's icons, all drawn from the same book. iOS remembers which one is set, so nothing
/// here stores it.
enum AppIcon: String, CaseIterable {
    case day = "Day"
    case night = "Night"
    case dawn = "Dawn"
    case dusk = "Dusk"
    case abyss = "Abyss"
    case ink = "Ink"
    case paper = "Paper"

    var displayName: String {
        switch self {
        case .day: NSLocalizedString("Day", comment: "Light app icon")
        case .night: NSLocalizedString("Night", comment: "Dark app icon")
        case .dawn: NSLocalizedString("Dawn", comment: "App icon: salmon sky, orange sun")
        case .dusk: NSLocalizedString("Dusk", comment: "App icon: violet")
        case .abyss: NSLocalizedString("Abyss", comment: "App icon: deep teal")
        case .ink: NSLocalizedString("Ink", comment: "App icon: black and gold")
        case .paper: NSLocalizedString("Paper", comment: "App icon: off-white and gray")
        }
    }

    /// The icon as a picture: an icon set cannot be read back as one.
    var preview: String { "IconPreview/\(rawValue)" }

    /// Day is the app's own icon, which iOS calls nil.
    var alternateName: String? { self == .day ? nil : rawValue }

    /// An iPad app on the Mac cannot change its icon.
    @MainActor static var canChange: Bool { UIApplication.shared.supportsAlternateIcons }

    @MainActor static var current: Self {
        UIApplication.shared.alternateIconName.flatMap(Self.init) ?? .day
    }

    /// iOS says so in an alert of its own each time.
    @MainActor func apply() {
        guard Self.canChange, self != Self.current else { return }
        UIApplication.shared.setAlternateIconName(alternateName)
    }
}
