import Foundation

/// Rules that spare the band's battery.
///
/// The band keeps everything in its own memory, so it doesn't have to send every heartbeat while
/// nobody is looking. Live heart rate is only on while a page shows it; the rest is fetched from the
/// memory in one go. Fewer, bigger downloads cost the radio less than many small ones.
/// Nothing is lost: the band frees memory only after Umbra saved it.
public enum BandPower {
    /// How often the band's memory is fetched while Umbra is on screen, like WHOOP's own app.
    public static let downloadInterval: TimeInterval = 15 * 60
    /// The same in the background. Opening Umbra always fetches the rest.
    public static let backgroundInterval: TimeInterval = 30 * 60
    /// The same with a nearly empty band.
    public static let lowBatteryInterval: TimeInterval = 60 * 60
    static let lowBattery = 20.0
    /// Opening Umbra fetches what's new, unless that was just done.
    public static let openInterval: TimeInterval = 90
    /// Memory this recent proves that the band is really recording.
    static let provenWindow: TimeInterval = 20 * 60
    /// Live heart rate stays on this long after you leave the pages that show it, so quick switches cost nothing.
    public static let liveLinger: TimeInterval = 60
    /// After this many broken downloads in a row the memory can't be trusted.
    static let failureLimit = 3

    /// How far the download on this connection is.
    public enum Download: Equatable, Sendable {
        /// Not finished yet. The band still has everything.
        case pending
        /// Got everything.
        case complete
        /// Broke off this many times in a row.
        case failed(Int)
    }

    /// Whether the band has to send live heart rate.
    /// - Parameters:
    ///   - isWatched: a page that shows live heart rate is on screen.
    ///   - memoryWorks: this band's memory has been downloaded before.
    ///   - newestStored: the time of the newest record that came out of the band's memory.
    public static func needsLiveStream(isWatched: Bool, memoryWorks: Bool, download: Download, newestStored: Date?, now: Date) -> Bool {
        if isWatched || !memoryWorks { return true }
        switch download {
        case .pending:
            // A band that comes back into range many times a day doesn't go live each time.
            return false
        case .failed(let times):
            return times >= failureLimit
        case .complete:
            // No recent records: the band may not be recording (its clock can be lost after an empty battery).
            guard let newestStored else { return true }
            return now.timeIntervalSince(newestStored) > provenWindow
        }
    }

    /// In the background iOS pauses timers. Small messages from the band wake Umbra up, and then this decides.
    public static func isDownloadDue(lastStart: Date?, now: Date, isOpen: Bool, batteryPercent: Double? = nil, isCharging: Bool = false) -> Bool {
        let isLow = !isCharging && (batteryPercent ?? 100) <= lowBattery
        let interval = isLow ? lowBatteryInterval : isOpen ? downloadInterval : backgroundInterval
        return lastStart.map { now.timeIntervalSince($0) >= interval } ?? true
    }
}
