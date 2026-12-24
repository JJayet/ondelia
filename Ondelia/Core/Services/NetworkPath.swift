import Network
import Observation

/// Whether the device has a network a download kept off mobile data can use.
@MainActor
@Observable
final class NetworkPath {
    static let shared = NetworkPath()

    private(set) var hasWiFi = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { @Sendable path in
            // A personal hotspot is Wi-Fi on someone's mobile data.
            let hasWiFi = path.status == .satisfied && !path.usesInterfaceType(.cellular) && !path.isExpensive
            Task { @MainActor in NetworkPath.shared.hasWiFi = hasWiFi }
        }
        monitor.start(queue: .global(qos: .utility))
    }
}
