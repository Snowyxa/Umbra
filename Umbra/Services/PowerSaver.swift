import Foundation
import Observation

/// Follows the iPhone's Low Power Mode. While it's on, things that only move to look nice move less.
/// Exercise figures, timers and the live heart rate stay as they are: you're using those.
@MainActor
@Observable
final class PowerSaver {
    static let shared = PowerSaver()
    private(set) var isOn = ProcessInfo.processInfo.isLowPowerModeEnabled

    private init() {
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isOn = ProcessInfo.processInfo.isLowPowerModeEnabled }
        }
    }

    /// Seconds between two drawings: half as many a second in Low Power Mode.
    static func interval(perSecond: Double) -> TimeInterval { (shared.isOn ? 2 : 1) / perSecond }
}
