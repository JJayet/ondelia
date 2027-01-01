import Foundation

extension TimeInterval {
    /// `1:02:03`, or `2:03` under an hour. The transport clock: player, chapters, bookmarks.
    var clockFormatted: String {
        let duration = Duration.seconds(max(self, 0))
        return duration >= .seconds(3600)
            ? duration.formatted(.time(pattern: .hourMinuteSecond))
            : duration.formatted(.time(pattern: .minuteSecond))
    }

    /// "12 minutes, 4 seconds", for VoiceOver, which reads a clock digit by digit.
    var spelledOut: String {
        Duration.seconds(max(self, 0).rounded()).formatted(
            .units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2)
        )
    }

    /// `2h 5m`, `2h`, or `5m`. The coarse form used for totals and library rows.
    var hoursMinutesFormatted: String {
        let hours = Int(self) / 3600
        let minutes = (Int(self) % 3600) / 60
        switch (hours, minutes) {
        case (0, _): return "\(minutes)m"
        case (_, 0): return "\(hours)h"
        default: return "\(hours)h \(minutes)m"
        }
    }

    /// "5h 54m left", on a line of its own; the seconds count down through the last minute.
    var timeLeftLabel: String { Self.timeLeftLabel(timeLeftFormatted) }

    /// The same after something else on the line: "Chapter 14 · 5h 54m left".
    var timeLeftInline: String {
        String(format: NSLocalizedString("%@ left", comment: "Remaining listening time"), timeLeftFormatted)
    }

    private var timeLeftFormatted: String { self < 60 ? clockFormatted : hoursMinutesFormatted }

    /// "23:51 left". Not the "%@ left" key, which French starts in lower case, for mid-sentence.
    static func timeLeftLabel(_ time: String) -> String {
        String(
            format: NSLocalizedString("timeLeft.ownLine", value: "%@ left", comment: "Listening time left, on a line of its own"),
            time
        )
    }
}
