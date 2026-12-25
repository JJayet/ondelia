import SwiftUI

enum AppTheme: Int, CaseIterable {
    case system = 0
    case light = 1
    case dark = 2
    
    var displayName: String {
        switch self {
        case .system: return NSLocalizedString("Auto", comment: "Theme choice: follows the appearance of iOS")
        case .light: return NSLocalizedString("Light", comment: "Light appearance theme")
        case .dark: return NSLocalizedString("Dark", comment: "Dark appearance theme")
        }
    }
    
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// What the player, an audiobook's page and a collection's are drawn on.
enum BookBackground: String, CaseIterable {
    static let key = "bookBackground"

    /// Each book keeps the mood of its cover.
    case cover
    /// The listener's colour, as everywhere else.
    case accent

    var displayName: String {
        switch self {
        case .cover: NSLocalizedString("The Cover", comment: "Book background choice: tinted by the cover")
        case .accent: NSLocalizedString("My Color", comment: "Book background choice: the listener's color")
        }
    }
}

enum SkipInterval: Int, CaseIterable {
    case ten = 10
    case fifteen = 15
    case thirty = 30
    case sixty = 60
    
    var displayName: String {
        return "\(rawValue)s"
    }
    
    var seconds: TimeInterval {
        return TimeInterval(rawValue)
    }
}
