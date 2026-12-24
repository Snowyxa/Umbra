import Foundation

/// Rules that spare the band's battery.
///
/// The band keeps everything in its own memory, so it doesn't have to send every heartbeat while
/// nobody is looking. With Umbra in the background the live stream goes off and the memory is
/// fetched in one go every half hour. Nothing is lost: the band frees memory only after Umbra saved it.
public enum BandPower {
    /// How often the band's memory is fetched.
    public static let downloadInterval: TimeInterval = 30 * 60
    /// Memory this recent proves that the band is really recording.
    static let provenWindow: TimeInterval = 10 * 60

    /// Whether the band has to send live heart rate.
    /// - Parameters:
    ///   - isOpen: Umbra is on screen.
    ///   - downloaded: the last download on this connection got everything.
    ///   - newestStored: the time of the newest record that came out of the band's memory.
    public static func needsLiveStream(isOpen: Bool, downloaded: Bool, newestStored: Date?, now: Date) -> Bool {
        if isOpen || !downloaded { return true }
        // No recent records: the band may not be recording (its clock can be lost after an empty battery).
        guard let newestStored else { return true }
        return now.timeIntervalSince(newestStored) > provenWindow
    }

    /// In the background iOS pauses timers. Small messages from the band wake Umbra up, and then this decides.
    public static func isDownloadDue(lastStart: Date?, now: Date) -> Bool {
        lastStart.map { now.timeIntervalSince($0) >= downloadInterval } ?? true
    }
}
