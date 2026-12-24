import CoreMotion
import UIKit

/// Listens for a shake as a sleep timer runs out, and for a moment after it stopped playback:
/// the listener who is still awake gets the timer again without looking at the screen.
@MainActor
final class SleepShakeMonitor {
    /// Settings key. On by default.
    static let enabledKey = "playback.shakeRestartsSleepTimer"
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    /// How long before the timer runs out a shake counts.
    static let leadTime: TimeInterval = 30
    /// And after. The system gives an app that stopped playing about half a minute.
    private static let graceTime: Duration = .seconds(25)

    private let motion = CMMotionManager()
    private var detector = ShakeDetector()
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private var grace: Task<Void, Never>?

    func start(onShake: @escaping @MainActor () -> Void) {
        guard Self.isEnabled, motion.isAccelerometerAvailable, !motion.isAccelerometerActive else { return }
        detector = ShakeDetector()
        motion.accelerometerUpdateInterval = 1 / 50
        motion.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            let (acceleration, time) = (data.acceleration, data.timestamp)
            MainActor.assumeIsolated {
                guard let self, self.motion.isAccelerometerActive,
                      self.detector.add(x: acceleration.x, y: acceleration.y, z: acceleration.z, at: time) else { return }
                self.stop()
                onShake()
            }
        }
    }

    /// Playback just stopped, and with it the app's reason to run in the background.
    func startAfterStop(onShake: @escaping @MainActor () -> Void) {
        start(onShake: onShake)
        guard motion.isAccelerometerActive else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Sleep timer shake") { [weak self] in
            self?.stop()
        }
        grace = Task { [weak self] in
            try? await Task.sleep(for: Self.graceTime)
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        grace?.cancel()
        grace = nil
        if motion.isAccelerometerActive { motion.stopAccelerometerUpdates() }
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
