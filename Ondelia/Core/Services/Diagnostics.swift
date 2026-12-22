import Foundation
import MetricKit

/// The crash, hang and launch reports iOS collects about the app, kept on the device. Nothing is
/// sent: the listener shares them from Settings when they report a problem.
nonisolated final class Diagnostics: NSObject, MXMetricManagerSubscriber, Sendable {
    static let shared = Diagnostics()

    static let folder = URL.applicationSupportDirectory.appending(path: "Diagnostics", directoryHint: .isDirectory)
    /// iOS delivers at most one of each kind a day: about two weeks.
    private static let limit = 30

    func start() {
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads { Self.keep(payload.jsonRepresentation(), kind: "metrics", at: payload.timeStampEnd) }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let crashes = payload.crashDiagnostics?.count ?? 0
            let hangs = payload.hangDiagnostics?.count ?? 0
            Log.ui.error("Diagnostics received: \(crashes, privacy: .public) crashes, \(hangs, privacy: .public) hangs")
            Self.keep(payload.jsonRepresentation(), kind: "diagnostics", at: payload.timeStampEnd)
        }
    }

    /// The reports kept, the newest first.
    static func reports(in folder: URL = folder) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return (files ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func keep(_ report: Data, kind: String, at date: Date, in folder: URL = folder) {
        // The date first, so names sort by age.
        let name = "\(date.formatted(.iso8601.timeSeparator(.omitted)))-\(kind).json"
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try report.write(to: folder.appending(path: name), options: .atomic)
            for old in reports(in: folder).dropFirst(limit) { try FileManager.default.removeItem(at: old) }
        } catch {
            Log.ui.error("A diagnostics report could not be kept: \(error)")
        }
    }
}
