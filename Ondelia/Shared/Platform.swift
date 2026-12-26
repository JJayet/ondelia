import Foundation

enum Platform {
    /// The iPad app, running on a Mac.
    static let isMac = ProcessInfo.processInfo.isiOSAppOnMac
}
