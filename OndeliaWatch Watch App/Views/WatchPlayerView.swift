import Accessibility
import LibraryModels
import SwiftUI
import WatchKit
import WatchSync

/// The player screen. Drives the local player when the audio is here, and the phone when it
/// is not — same layout either way, with a line under the title saying which.
struct WatchPlayerView: View {
    let book: AudiobookModel

    private var sync: PhoneSyncService { .shared }

    private var isPlayingOnPhone: Bool {
        sync.phoneNowPlaying?.bookID == book.id && sync.phoneNowPlaying?.isPlaying == true
    }

    var body: some View {
        // Nothing here moves by itself while the phone plays, so its seconds are counted for it. Otherwise
        // once an hour is as good as never. The system slows this down with the wrist down.
        TimelineView(.periodic(from: .now, by: isPlayingOnPhone ? 1 : 3600)) { timeline in
            WatchPlayerContentView(book: book, now: timeline.date)
        }
    }
}

private struct WatchPlayerContentView: View {
    let book: AudiobookModel
    /// The moment this is drawn for.
    let now: Date

    /// What one notch of the Crown moves, in seconds.
    private static let notch: TimeInterval = 15

    @State private var scrub: Double = 0
    @State private var isScrubbing = false
    /// Where the audiobook was when the Crown began to turn.
    @State private var scrubOrigin: TimeInterval = 0
    @State private var jump: CrownJump?
    @FocusState private var hasCrown: Bool
    @State private var showSpeed = false
    @State private var showSleep = false
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    private var audio: WatchAudioManager { .shared }
    private var sync: PhoneSyncService { .shared }

    private var isLoaded: Bool { audio.currentBook?.id == book.id && audio.isReady }
    /// The phone is the one making noise, so the transport talks to it.
    private var isRemote: Bool {
        sync.phoneNowPlaying?.bookID == book.id && !(isLoaded && audio.player.isPlaying)
    }

    private var elapsed: TimeInterval {
        if isScrubbing { return scrub }
        // It goes on over there, past what is written here and past a copy paused here.
        if isRemote, isPlaying, let position = sync.phonePosition(at: now) {
            return duration > 0 ? min(position, duration) : position
        }
        if isLoaded { return audio.player.currentTime }
        // Whichever side paused last wrote it.
        return book.currentPosition
    }

    private var duration: TimeInterval {
        isLoaded && audio.player.duration > 0 ? audio.player.duration : book.duration
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                // About as tall as each other: the play button stays under the finger.
                if let jump, isInReach { undoButton(jump) } else { header }
                progress
                transport
                WatchPlayerChipsView(book: book, showSpeed: $showSpeed, showSleep: $showSleep)
                    // Its chips answer over more than they draw.
                    .padding(.top, -8)
            }
            .padding(.horizontal, 4)
        }
        // The Crown turns on from where the binding stands: left at 0, or at where the screen
        // opened, one notch sent the listener back there.
        .onChange(of: Int(elapsed / 5), initial: true) {
            if !isScrubbing { scrub = elapsed }
        }
        .navigationTitle(Text(book.displayTitle))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Or the ScrollView has the Crown: a default focus is not enough to take it.
            hasCrown = true
            await loadIfPossible()
        }
        .task(id: jump?.id) {
            guard jump != nil else { return }
            try? await Task.sleep(for: CrownJump.lifetime)
            if !Task.isCancelled { jump = nil }
        }
        .onChange(of: obstacle) { _, obstacle in
            if let obstacle { AccessibilityNotification.Announcement(obstacle).post() }
        }
        // A sheet takes the Crown, and does not give it back.
        .sheet(isPresented: $showSpeed, onDismiss: { hasCrown = true }) { SpeedPickerView(book: book) }
        .sheet(isPresented: $showSleep, onDismiss: { hasCrown = true }) { SleepTimerPickerView() }
        .userActivity("io.jayet.Isora.listening", isActive: true) { activity in
            activity.userInfo = ["bookID": book.id.uuidString, "position": elapsed]
            activity.isEligibleForHandoff = true
        }
    }

    // MARK: - Pieces

    private var header: some View {
        HStack(spacing: 8) {
            WatchCoverView(data: book.coverImageData, side: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.displayTitle)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                if let status { statusLine(status) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func undoButton(_ jump: CrownJump) -> some View {
        Button {
            WKInterfaceDevice.current().play(.click)
            self.jump = nil
            seek(to: jump.origin)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Back to \(jump.origin.clockFormatted)"))
                        .font(.footnote.weight(.semibold))
                    if let status { statusLine(status) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func statusLine(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(2)
    }

    /// Why it does not play, when something stops it; otherwise the chapter, and who plays it.
    private var status: String? {
        if let obstacle { return obstacle }
        var parts: [String] = []
        if let chapterNumber { parts.append("\(String(localized: "Ch.")) \(chapterNumber)") }
        if isRemote { parts.append(String(localized: "on iPhone")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var obstacle: String? {
        if audio.needsHeadphones { return String(localized: "Connect AirPods") }
        return audio.waitingForChapter.map { "\(String(localized: "Waiting for ch.")) \($0)" }
    }

    private var progress: some View {
        VStack(spacing: 2) {
            ProgressView(value: min(max(elapsed, 0), max(duration, 1)), total: max(duration, 1))
                .tint(tint)
            HStack {
                Text(clock(elapsed))
                Spacer()
                Text("-\(clock(duration - elapsed))")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Playback position"))
        .accessibilityValue(
            String(localized: "\(elapsed.spelledOut) elapsed, \((duration - elapsed).spelledOut) left")
        )
        .focusable()
        .focused($hasCrown)
        // Counted in notches: counted in seconds, one notch of 15 took the Crown several turns.
        .digitalCrownRotation(
            detent: Binding(get: { scrub / Self.notch }, set: { scrub = $0 * Self.notch }),
            from: 0,
            through: max(duration, 1) / Self.notch,
            by: 1,
            sensitivity: .low,
            isContinuous: false,
            isHapticFeedbackEnabled: true,
            onChange: { _ in beginScrub() },
            onIdle: endScrub
        )
    }

    /// With the wrist down the screen is redrawn too rarely for the seconds to be right.
    private func clock(_ time: TimeInterval) -> String {
        isLuminanceReduced ? max(time, 0).hoursMinutesFormatted : time.clockFormatted
    }

    private var transport: some View {
        HStack(spacing: 6) {
            skipButton(.backward)
            Button(action: togglePlayback) {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .frame(width: 52, height: 52)
                    .background(tint.opacity(0.35), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying ? String(localized: "Pause") : String(localized: "Play"))
            skipButton(.forward)
        }
    }

    private enum Skip { case backward, forward }

    /// 38 pt across, in the 44 a finger needs.
    private func skipButton(_ direction: Skip) -> some View {
        let isBack = direction == .backward
        let seconds = isBack ? sync.skipBackSeconds : sync.skipForwardSeconds
        return Button {
            skip(isBack ? -seconds : seconds)
        } label: {
            Image(systemName: "\(isBack ? "gobackward" : "goforward").\(Int(seconds))")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 38, height: 38)
                .background(.quaternary, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canSeek)
        .accessibilityLabel(isBack ? String(localized: "Skip Backward") : String(localized: "Skip Forward"))
        .accessibilityValue(seconds.spelledOut)
    }

    // MARK: - State

    /// There is a position to move: the phone's, or this book's once it is loaded here. The
    /// player may still hold another book.
    private var canSeek: Bool { isRemote || isLoaded }

    /// Whether a seek gets to what plays: a phone out of reach does not hear of it.
    private var isInReach: Bool { isRemote ? sync.isReachable : isLoaded }

    private var isPlaying: Bool {
        isRemote ? (sync.phoneNowPlaying?.isPlaying ?? false) : (isLoaded && audio.player.isPlaying)
    }

    private var chapterNumber: Int? {
        book.chapter(at: elapsed).map { Int($0.chapterNumber) }
    }

    private var tint: Color {
        CoverTint.color(for: book.coverImageData) ?? .accentColor
    }

    // MARK: - Actions

    private func loadIfPossible() async {
        let hasFiles = !WatchTransferState.shared.readyChapters(bookID: book.id).isEmpty
        let streams = !isRemote && WatchServerAccount.shared.canStream(book)
        guard !isLoaded, hasFiles || streams else { return }
        await audio.load(book)
    }

    private func togglePlayback() {
        WKInterfaceDevice.current().play(.click)
        guard !isRemote else {
            sync.send(RemoteCommand.toggle)
            return
        }
        guard isLoaded else {
            Task { await audio.loadAndPlay(book) }
            return
        }
        audio.toggle()
    }

    private func skip(_ seconds: TimeInterval) {
        guard canSeek else { return }
        guard !isRemote else {
            sync.send(seconds > 0 ? .skipForward(seconds) : .skipBackward(-seconds))
            return
        }
        seconds > 0 ? audio.skipForward() : audio.skipBackward()
    }

    private func beginScrub() {
        guard canSeek, !isScrubbing else { return }
        scrubOrigin = elapsed
        isScrubbing = true
    }

    private func endScrub() {
        // It turned with nothing to move: back to where it stands for.
        guard isScrubbing else {
            scrub = elapsed
            return
        }
        isScrubbing = false
        guard canSeek else { return }
        if isInReach { jump = CrownJump(from: scrubOrigin, to: scrub, after: jump) }
        seek(to: scrub)
    }

    private func seek(to time: TimeInterval) {
        guard !isRemote else {
            sync.send(RemoteCommand.seek(time))
            // Until it answers, or a second turn would start from where the first one did.
            if sync.isReachable { sync.followPhone(bookID: book.id, position: time, at: .now) }
            return
        }
        guard isLoaded else { return }
        audio.seek(to: time)
    }
}
