import Foundation

/// Rules that spare the band's battery, and the radio your phone shares with your earphones and Wi-Fi.
///
/// The band keeps everything in its own memory, so it doesn't have to send every heartbeat while
/// nobody is looking. Live heart rate is only on while a page shows it; the rest is fetched from the
/// memory in one go. Fewer, bigger downloads cost the radio less than many small ones.
/// Nothing is lost: the band frees memory only after Umbra saved it.
public enum BandPower {
    /// How often the band's memory is fetched while Umbra is on screen, like WHOOP's own app.
    public static let downloadInterval: TimeInterval = 15 * 60
    /// The same in the background. Opening Umbra always fetches the rest.
    public static let backgroundInterval: TimeInterval = 60 * 60
    /// The same in the background while you listen to something. Well under the 3 hours after which
    /// "No band data" is sent.
    public static let listeningInterval: TimeInterval = 90 * 60
    /// The same with a nearly empty band.
    public static let lowBatteryInterval: TimeInterval = 60 * 60
    static let lowBattery = 20.0
    /// Opening Umbra fetches what's new, unless that was just done.
    static let openInterval: TimeInterval = 90
    /// The same while you listen to something.
    static let openListeningInterval: TimeInterval = 5 * 60
    /// A link that breaks sooner than this counts as a failed one.
    public static let shortLink: TimeInterval = 120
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
    /// `isListening` is only asked for in the background, and only when a download would start otherwise.
    public static func isDownloadDue(last: Date?, now: Date, isOpen: Bool, batteryPercent: Double? = nil, isCharging: Bool = false,
                                     isListening: @autoclosure () -> Bool = false) -> Bool {
        // A time in the future means the phone's clock was changed: that says nothing.
        guard let last, last <= now else { return true }
        let isLow = !isCharging && (batteryPercent ?? 100) <= lowBattery
        let waited = now.timeIntervalSince(last)
        guard waited >= (isLow ? lowBatteryInterval : isOpen ? downloadInterval : backgroundInterval) else { return false }
        return isOpen || waited >= listeningInterval || !isListening()
    }

    /// Opening Umbra, or coming back to a page with live numbers: fetch the last minutes, unless that was just done.
    public static func isOpenDownloadDue(last: Date?, now: Date, isListening: @autoclosure () -> Bool = false) -> Bool {
        guard let last, last <= now else { return true }
        let waited = now.timeIntervalSince(last)
        return waited > openListeningInterval || (waited > openInterval && !isListening())
    }

    /// The pause after each part of a gentle download, so earphones and Wi-Fi get at least as much time on the air
    /// as the band just took.
    public static func breather(after transfer: TimeInterval) -> TimeInterval { min(0.4, max(0.05, transfer)) }

    /// Seconds iOS waits before connecting again, after this many links in a row that failed or broke right away.
    /// At the edge of the band's reach, trying again at once keeps the radio busy for nothing.
    public static func reconnectDelay(failures: Int) -> Int {
        switch failures {
        case ...0: return 0
        case 1: return 2
        case 2: return 5
        case 3: return 15
        default: return 60
        }
    }
}
