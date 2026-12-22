import CoreFoundation
import Foundation
import NowPlayingShared

private func playbackCommandCallback(
    _: CFNotificationCenter?,
    observer: UnsafeMutableRawPointer?,
    _: CFNotificationName?,
    _: UnsafeRawPointer?,
    _: CFDictionary?
) {
    guard let observer else { return }
    let coordinator = Unmanaged<PlaybackCommandCoordinator>.fromOpaque(observer).takeUnretainedValue()
    Task { @MainActor in coordinator.consumePendingCommand() }
}

@MainActor
@Observable
final class PlaybackCommandCoordinator {
    init() {
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            playbackCommandCallback,
            NowPlayingSharedStore.commandNotificationName as CFString,
            nil,
            .deliverImmediately
        )
    }

    deinit {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            CFNotificationName(NowPlayingSharedStore.commandNotificationName as CFString),
            nil
        )
    }

    func consumePendingCommand() {
        guard let command = NowPlayingSharedStore.consumePlaybackCommand() else { return }
        Task { await PlaybackCommands.perform(command) }
    }
}
