import AVFAudio
import CoreBluetooth
import Foundation
import Observation
import UIKit
import UmbraKit

/// Talks to the WHOOP 5.0 band over Bluetooth.
///
/// Reads live heart rate (+ beat gaps), battery, band events and the band's own memory.
/// It keeps reconnecting by itself, also while Umbra is in the background.
@MainActor
@Observable
final class BandManager: NSObject {
    private(set) var status = BandStatus()
    /// Firmware, model, serial… from the standard Device Information service.
    private(set) var deviceInfo: [String: String] = [:]
    private(set) var isSyncing = false

    /// One live reading, kept briefly for the Health Monitor's moving line.
    struct LivePoint: Equatable {
        var time: Date
        var bpm: Int
    }
    /// The last two minutes of live heart rate (newest last).
    private(set) var recentLive: [LivePoint] = []
    /// The last beat gaps (ms) from the live stream, newest last. Used for live HRV.
    private(set) var recentGaps: [Double] = []
    /// Which channel the newest live reading came on: "WHOOP" (full stream, with beat gaps) or "Standard".
    private(set) var liveSource: String?
    private static let liveWindow: TimeInterval = 120
    @ObservationIgnored private var lastWhoopLive: Date?

    /// The live number. Kept apart from `status`, so a heartbeat only redraws what shows it.
    private(set) var liveHeartRate: Int?

    /// Umbra is in the background: everything is still saved, but nothing on screen is kept up to date.
    @ObservationIgnored var isQuiet = false {
        didSet {
            guard isQuiet != oldValue else { return }
            lingering?.cancel()
            updateLiveStream()
            if isQuiet {
                recentLive.removeAll()
                recentGaps.removeAll()
                // Still sending: the memory wasn't read lately. Reading it now lets the live stream go off right after,
                // instead of at the next regular download (up to an hour with a nearly empty band).
                if streamIsOn, historyAccess != .liveOnly { startHistory() }
                // No band yet: looking for one goes on when you open Umbra again.
                if status.connection == .searching { central?.stopScan() }
            } else if let latestSync, latestSync != status.lastSync {
                status.lastSync = latestSync
            }
        }
    }
    /// The tab on screen shows live heart rate (Home and Health do). On the others the band can be quiet.
    @ObservationIgnored var showsLive = true {
        didSet {
            guard showsLive != oldValue, !isQuiet else { return }
            lingering?.cancel()
            if showsLive {
                let wasOff = !streamIsOn
                updateLiveStream()
                // The minutes without the stream are only in the band's memory.
                if wasOff, isReady { downloadWhatsNew() }
            } else {
                lingering = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(BandPower.liveLinger))
                    guard !Task.isCancelled else { return }
                    self?.updateLiveStream()
                }
            }
        }
    }
    @ObservationIgnored private var lingering: Task<Void, Never>?
    /// The real sync time. `status.lastSync` follows it every 20 seconds, which is plenty for a clock without seconds.
    @ObservationIgnored private var latestSync: Date?

    private func clearLive() {
        if liveHeartRate != nil { liveHeartRate = nil }
    }

    /// Called for every heart-rate reading (bpm, beat gaps in ms).
    var onHeartRate: ((Int, [Double]) -> Void)?
    /// Called with each downloaded history chunk. Must save it before returning true:
    /// the band frees that memory right after.
    var onHistory: (([HeartSample], [BodySample]) -> Bool)?
    /// Called once per connection when commands can be sent (the alarm is programmed again here).
    var onReady: (() -> Void)?
    /// Called when the battery level or charging changes.
    var onBattery: ((Double, Bool) -> Void)?
    /// Called after a download that brought something in: how long it took, and whether you were listening to something.
    var onDownload: ((TimeInterval, Bool) -> Void)?
    /// Called when the Bluetooth link to the band ends.
    var onDisconnect: (() -> Void)?

    /// Whether the band lets Umbra download its memory. Checked again on every connection,
    /// so going back to firmware that allows it starts syncing by itself.
    private(set) var historyAccess = HistoryAccess(rawValue: UserDefaults.standard.string(forKey: "umbra.historyAccess") ?? "") ?? .unknown
    /// True while history is downloading.
    private(set) var isDownloadingHistory = false
    /// True once a history run on this connection finished with nothing left on the band
    /// (or the firmware is locked, so there's nothing to download). False until then.
    private(set) var historyUpToDate = false
    /// Connected, but the band's memory isn't fully downloaded yet: orange dot, "Syncing…".
    var bandHasMore: Bool {
        status.connection == .connected && (isDownloadingHistory || (!historyUpToDate && historyAccess != .liveOnly))
    }
    /// Why the last download broke off, for the Band page. Nil when it went well.
    private(set) var historyProblem: String?
    /// The band sends live heart rate now.
    @ObservationIgnored private var streamIsOn = false
    /// The live stream was off, so the last minutes are only in the band's memory.
    @ObservationIgnored private var streamWasOff = false
    /// Newest record that came out of the band's memory.
    @ObservationIgnored private var newestStored: Date?
    @ObservationIgnored private var lastHistoryStart: Date?
    /// Every byte that came in since Umbra started.
    @ObservationIgnored private(set) var bytesReceived = 0
    /// This download pauses after every part, so music and Wi-Fi keep their share of the radio.
    @ObservationIgnored private var isGentle = false
    /// The last gentle download broke off: the next one doesn't pause, in case the band can't stand waiting.
    @ObservationIgnored private var gentleFailed = false
    /// The pause before the band hears that a part was saved.
    @ObservationIgnored private var breather: Task<Void, Never>?
    /// When the band started sending the current part.
    @ObservationIgnored private var partStart = Date()
    @ObservationIgnored private var isListening = false
    /// Links in a row that failed or broke right away.
    @ObservationIgnored private var linkFailures = 0
    @ObservationIgnored private var linkStart: Date?
    /// Umbra was just opened, or the band just dropped out: iOS needs a few seconds to hand it back.
    /// The screens don't call that "not connected" until this runs out.
    private(set) var isSettling = false
    @ObservationIgnored private var settling: Task<Void, Never>?
    private static let settleTime: Duration = .seconds(20)

    /// The link as the screens show it.
    var link: SyncStatus.Link {
        switch status.connection {
        case .connected: return .connected
        case .bluetoothOff: return .disconnected
        case .searching, .connecting, .disconnected: return isSettling && !isUnpaired ? .reconnecting : .disconnected
        }
    }

    /// Heart readings downloaded in the current run.
    private(set) var historyReadings = 0

    /// Where a firmware flash is, for the Settings screen. `.idle` when nothing is happening.
    private(set) var firmwareOutcome: FirmwareFlash.Outcome = .idle
    /// Upload progress for the firmware image, 0...1.
    private(set) var firmwareProgress: Double = 0
    /// A cancel is waiting for the band to answer the command in flight.
    private(set) var firmwareCancelling = false
    /// An earlier install on this band ended with an unknown result. Kept across app restarts;
    /// no new flash is allowed until the user has checked the band and cleared it.
    private(set) var firmwareUnresolved = false

    let log: PacketLog
    /// Keeps every raw byte from the band in day files, for re-reading with better decoders later.
    var raw: RawRecorder?

    private var central: CBCentralManager?
    private var band: CBPeripheral?
    private var commandCharacteristic: CBCharacteristic?
    @ObservationIgnored private var heartRateCharacteristic: CBCharacteristic?
    // Changed with every packet, and no screen shows them.
    @ObservationIgnored private var assemblers: [CBUUID: FrameAssembler] = [:]
    @ObservationIgnored private var sequencer = CommandSequencer()
    /// The band's own clock, checked on every connection.
    @ObservationIgnored private(set) var clock = BandClock()
    @ObservationIgnored private var clockWatch: Task<Void, Never>?
    /// Looks once per connection whether another app left the broadcast on.
    @ObservationIgnored private var broadcastCheck = BroadcastCheck()
    @ObservationIgnored private var broadcastWatch: Task<Void, Never>?
    @ObservationIgnored private var history = HistorySync()
    @ObservationIgnored private var historyWatch: Task<Void, Never>?
    @ObservationIgnored private var historyTimer: Task<Void, Never>?
    @ObservationIgnored private var firmware = FirmwareFlash()
    @ObservationIgnored private var firmwareWatch: Task<Void, Never>?
    /// While true, only firmware commands may be written: no history, alarm, broadcast or other
    /// traffic can land between blocks, or between verify and install.
    @ObservationIgnored private var flashOwnsLink = false
    /// The battery level was read on the current connection (an older reading says nothing now).
    /// The firmware screen waits for this, so it's not ignored.
    private var batteryReadThisLink = false
    private static let firmwareUnresolvedKey = "umbra.firmwareUnresolvedBands"
    /// While connected, this often Umbra looks whether it's time for new history (see `BandPower`).
    private static let historyCheckInterval: Duration = .seconds(5 * 60)
    private static let historyAccessKey = "umbra.historyAccess"

    private static let restoreIdentifier = "app.umbra.band-central"
    private static let savedBandKey = "umbra.savedBandIdentifier"
    /// Devices that showed WHOOP's own service. A chest strap has the standard heart rate service too.
    private static let provenBandsKey = "umbra.provenBands"
    /// Found while searching, but not a WHOOP: left alone until you tap "Pair a band" or Umbra restarts.
    @ObservationIgnored private var skippedDevices: Set<UUID> = []
    private static let lastSyncKey = "umbra.lastSync"
    private static let batteryKey = "umbra.lastBattery"
    private static let batteryPaceKey = "umbra.batteryPace"
    /// How long a charge lasts, measured on this band.
    private(set) var batteryPace = UserDefaults.standard.data(forKey: "umbra.batteryPace")
        .flatMap { try? JSONDecoder().decode(BatteryPace.self, from: $0) } ?? BatteryPace()
    private static let bandUseKey = "umbra.bandUse"
    /// What Umbra asked of the band since it was last charged.
    @ObservationIgnored private(set) var bandUse = BandManager.savedBandUse() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(bandUse), forKey: Self.bandUseKey) }
    }
    private static func savedBandUse() -> BandUse {
        var use = UserDefaults.standard.data(forKey: bandUseKey).flatMap { try? JSONDecoder().decode(BandUse.self, from: $0) } ?? BandUse()
        use.forgetOpenStream()
        return use
    }
    private static let batteryLogKey = "umbra.batteryLog"
    /// The battery day by day. Goes along with the files you share.
    @ObservationIgnored private(set) var batteryLog = BandManager.savedBatteryLog() {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(batteryLog), forKey: Self.batteryLogKey) }
    }
    private static func savedBatteryLog() -> BatteryLog {
        var log = UserDefaults.standard.data(forKey: batteryLogKey).flatMap { try? JSONDecoder().decode(BatteryLog.self, from: $0) } ?? BatteryLog()
        log.launched(version: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
        return log
    }
    @ObservationIgnored private var lastSyncSaved = Date.distantPast
    /// Remembered: iOS often starts Umbra again in the background, and that's no reason to download everything anew.
    @ObservationIgnored private var lastHistoryEnd = UserDefaults.standard.object(forKey: "umbra.lastHistoryEnd") as? Date {
        didSet { UserDefaults.standard.set(lastHistoryEnd, forKey: "umbra.lastHistoryEnd") }
    }
    @ObservationIgnored private var historyRetries = 0
    @ObservationIgnored private var historyRetry: Task<Void, Never>?
    private static let unpairedKey = "umbra.unpaired"
    private var isReady = false
    /// Set by the app from the "Broadcast heart rate" switch; re-sent on every connection.
    var broadcastOnConnect = false
    /// Broadcasting was switched off while the band couldn't hear it. Until it does, it keeps broadcasting (and draining).
    private static let broadcastOffPendingKey = "umbra.broadcastOffPending"
    @ObservationIgnored private var lastHeartRateLog: [String: Date] = [:]

    /// True after "Unpair band": Umbra stays away from the band until you pair again.
    private(set) var isUnpaired = UserDefaults.standard.bool(forKey: "umbra.unpaired")
    private let deviceInformationService = CBUUID(string: WhoopUUID.deviceInformationService)

    private let heartRateService = CBUUID(string: WhoopUUID.heartRateService)
    private let heartRateMeasurement = CBUUID(string: WhoopUUID.heartRateMeasurement)
    private let batteryService = CBUUID(string: WhoopUUID.batteryService)
    private let batteryLevel = CBUUID(string: WhoopUUID.batteryLevel)
    private let whoopService = CBUUID(string: WhoopUUID.whoop5Service)
    private let commandToStrap = CBUUID(string: WhoopUUID.commandToStrap)
    private let notifyingWhoopCharacteristics: Set<CBUUID> = [
        CBUUID(string: WhoopUUID.commandFromStrap),
        CBUUID(string: WhoopUUID.eventsFromStrap),
        CBUUID(string: WhoopUUID.dataFromStrap)
    ]

    init(log: PacketLog) {
        self.log = log
        super.init()
        refreshFirmwareUnresolved()
        if UserDefaults.standard.object(forKey: Self.provenBandsKey) == nil {
            // A band from before this check stays paired, whatever it shows.
            UserDefaults.standard.set([savedIdentifier].compactMap { $0 }, forKey: Self.provenBandsKey)
        }
        if let saved = UserDefaults.standard.object(forKey: Self.lastSyncKey) as? Date {
            status.lastSync = saved
        }
        // The last known battery, so the header isn't empty while the band reconnects.
        status.batteryPercent = UserDefaults.standard.object(forKey: Self.batteryKey) as? Double
    }

    // MARK: - Link and sync time

    private func beginSettling() {
        guard !isUnpaired else { return }
        isSettling = true
        settling?.cancel()
        settling = Task { [weak self] in
            try? await Task.sleep(for: Self.settleTime)
            guard !Task.isCancelled else { return }
            self?.isSettling = false
        }
    }

    private func endSettling() {
        settling?.cancel()
        settling = nil
        isSettling = false
    }

    /// Everything the band has up to `now` is on the phone. This is the only place the sync time moves
    /// forward, so "Last synced" is never just the current time while data is still missing.
    private func markSynced(_ now: Date) {
        latestSync = now
        let shown = status.lastSync ?? .distantPast
        if now.timeIntervalSince(shown) > (isQuiet ? 600 : 20) || now < shown { status.lastSync = now }
        // Live data calls this every second: write it to disk once a minute, or every 5 in the background.
        if now.timeIntervalSince(lastSyncSaved) > (isQuiet ? 300 : 60) { saveSyncTime() }
    }

    /// Writes the sync time to disk (also when the band drops out or Umbra closes).
    func saveSyncTime() {
        guard let lastSync = latestSync ?? status.lastSync else { return }
        lastSyncSaved = Date()
        UserDefaults.standard.set(lastSync, forKey: Self.lastSyncKey)
    }

    private func applyBattery(_ update: BatteryUpdate) {
        let before = status.batteryPercent
        let updated = status.applying(update)
        // The band often repeats itself: then nothing has to be redrawn or saved.
        guard updated != status else { return }
        status = updated
        guard let percent = status.batteryPercent else { return }
        UserDefaults.standard.set(percent, forKey: Self.batteryKey)
        batteryPace.add(percent: percent, isCharging: status.isCharging, at: Date())
        batteryLog.battery(percent: percent, isCharging: status.isCharging, at: Date(), calendar: .current)
        // Also when it was charged while Umbra wasn't connected. One percent up is only rounding.
        if status.isCharging || percent > (before ?? percent) + 1 { bandUse.charged(at: Date()) }
        UserDefaults.standard.set(try? JSONEncoder().encode(batteryPace), forKey: Self.batteryPaceKey)
        onBattery?(percent, status.isCharging)
    }

    /// Umbra came to the front: get the band back if it's gone, and quietly fetch what's new.
    func refreshOnOpen() {
        guard !isUnpaired, central != nil else { return }
        switch status.connection {
        case .connected:
            downloadWhatsNew()
        case .disconnected, .searching:
            beginSettling()
            reconnect()
        case .connecting:
            beginSettling()
            // iOS is already waiting for the band; asking again would only start over. Unless it was told to take its time.
            if linkFailures > 0, let band {
                linkFailures = 0
                connect(band)
            }
        case .bluetoothOff:
            break
        }
    }

    /// You're looking again: fetch the last minutes, unless that was just done.
    private func downloadWhatsNew() {
        if BandPower.isOpenDownloadDue(last: lastHistoryEnd, now: Date(), isListening: Self.soundIsPlaying) {
            startHistory()
        } else if streamWasOff {
            // The band still has the last minutes. They come with the next download, so live data doesn't count as "all in".
            historyUpToDate = false
        }
    }

    /// Music, a podcast or a video from another app. This only looks: Umbra never touches the sound.
    private static var soundIsPlaying: Bool { AVAudioSession.sharedInstance().isOtherAudioPlaying }

    /// The band's Bluetooth identifier on this iPhone, used as the device ID when no serial is available.
    var savedIdentifier: String? {
        UserDefaults.standard.string(forKey: Self.savedBandKey)
    }

    /// Pull-to-sync: get the band back if needed, then fetch everything it still has.
    func syncNow() async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        if status.connection != .connected {
            guard !isUnpaired, status.connection != .bluetoothOff else { return }
            refreshOnOpen()
            for _ in 0..<150 where status.connection != .connected {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        guard status.connection == .connected else { return }
        send { WhoopFrame.command(.getBatteryLevel, sequence: $0) }
        // Asked less than a minute ago: the live stream has everything since then.
        if lastHistoryEnd.map({ Date().timeIntervalSince($0) > 60 }) ?? true { startHistory() }
        // At most two minutes; a longer download carries on in the background.
        for _ in 0..<1200 where clock.isChecking || isDownloadingHistory {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Lets gym machines and other apps read heart rate straight from the band.
    func setBroadcastHeartRate(_ enabled: Bool) {
        broadcastOnConnect = enabled
        broadcastCheck.cancel()
        let isHeard = isReady && !flashOwnsLink
        UserDefaults.standard.set(!enabled && !isHeard, forKey: Self.broadcastOffPendingKey)
        send { DeviceInformation.broadcastFrame(enabled: enabled, sequence: $0) }
        // A band that didn't hear it does what it did before.
        if isHeard { batteryLog.broadcast(enabled, at: Date(), calendar: .current) }
        log.note("broadcast heart rate \(enabled ? "on" : "off")")
    }

    /// Creates the Bluetooth manager. iOS shows the Bluetooth permission prompt the first time.
    func start() {
        guard central == nil else { return }
        // iOS can start Umbra in the background, without anyone looking.
        if UIApplication.shared.applicationState == .background { isQuiet = true }
        if savedIdentifier != nil { beginSettling() }
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier]
        )
    }

    func reconnect() {
        guard let central, central.state == .poweredOn, !isUnpaired else { return }
        linkFailures = 0
        linkStart = nil
        if let band {
            central.cancelPeripheralConnection(band)
        }
        band = nil
        findBand()
    }

    /// Forget the remembered band and look for one again (the nearest WHOOP wins).
    func pairNew() {
        forgetSavedBand()
        isUnpaired = false
        UserDefaults.standard.set(false, forKey: Self.unpairedKey)
        skippedDevices.removeAll()
        log.note("pairing a new band")
        reconnect()
    }

    /// Disconnect and forget the band. Recorded data stays on the phone.
    func unpair() {
        isUnpaired = true
        endSettling()
        UserDefaults.standard.set(true, forKey: Self.unpairedKey)
        if firmware.isActive {
            // Unpairing cuts the link: mid-install that means "unknown" for this band.
            firmware.connectionLost()
            firmwareChanged()
        }
        forgetSavedBand()
        let old = band
        band = nil
        commandCharacteristic = nil
        heartRateCharacteristic = nil
        batteryPace = BatteryPace()
        bandUse = BandUse()
        batteryLog.forgetBand()
        UserDefaults.standard.removeObject(forKey: Self.batteryPaceKey)
        if let central {
            central.stopScan()
            if let old { central.cancelPeripheralConnection(old) }
        }
        deviceInfo = [:]
        batteryReadThisLink = false
        status.connection = .disconnected
        stopHistory(reason: "unpaired")
        clearLive()
        log.note("unpaired")
    }

    /// Sends one command frame to the band.
    func send(_ makeFrame: (UInt8) -> WhoopFrame?) {
        guard band != nil, commandCharacteristic != nil, let frame = makeFrame(sequencer.take()) else {
            log.note("command skipped: band not ready")
            return
        }
        _ = write(frame)
    }

    /// Sends a command and returns its sequence number (nil when the band isn't ready).
    private func sendCommand(_ command: WhoopCommand, _ arguments: [UInt8]) -> UInt8? {
        guard band != nil, commandCharacteristic != nil else {
            log.note("command skipped: band not ready")
            return nil
        }
        let sequence = sequencer.take()
        guard write(.command(command, sequence: sequence, arguments: arguments)) else { return nil }
        return sequence
    }

    /// The only way a firmware command reaches the band: just the four update commands, only while
    /// the flash owns the link, and only with acknowledged writes.
    private func sendFirmwareCommand(_ command: WhoopCommand, _ arguments: [UInt8]) -> UInt8? {
        guard FirmwareFlash.commands.contains(command), flashOwnsLink,
              band != nil, commandCharacteristic?.properties.contains(.write) == true else {
            log.note("firmware command refused: \(command)")
            return nil
        }
        let sequence = sequencer.take()
        guard write(.command(command, sequence: sequence, arguments: arguments), firmware: true) else { return nil }
        return sequence
    }

    /// Writes one frame. While a firmware flash owns the link every other write is held back.
    @discardableResult
    private func write(_ frame: WhoopFrame, firmware isFirmware: Bool = false) -> Bool {
        guard let band, let characteristic = commandCharacteristic else { return false }
        if flashOwnsLink && !isFirmware {
            log.note("write held: firmware flash owns the link")
            return false
        }
        let bytes = frame.encoded()
        log.record("TX", bytes)
        raw?.record(.sent, bytes)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        band.writeValue(Data(bytes), for: characteristic, type: type)
        return true
    }

    // MARK: - The band's clock

    /// Checks the clock, sets it when it's off, and then asks for the band's memory.
    private func checkClock() {
        guard !flashOwnsLink, !firmwareUnresolved else { return }
        clock.start(now: Date()) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        clockWatch?.cancel()
        guard clock.isChecking else {
            downloadOnConnect()
            return
        }
        clockWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                self.updateClock { $0.checkTimeout(now: Date(), send: $1) }
            }
        }
    }

    private func updateClock(_ step: (inout BandClock, BandClock.Send) -> Void) {
        let wasChecking = clock.isChecking
        step(&clock) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        guard wasChecking, !clock.isChecking else { return }
        clockWatch?.cancel()
        clockWatch = nil
        let offset = clock.wasOffBy.map { "\(Int($0)) s off" } ?? "no answer"
        log.note("clock: \(offset), set \(clock.timesSet)×, \(clock.isRight ? "right" : "not confirmed")")
        if clock.timesSet > 0 {
            AppLog.info("Band clock: \(offset), set, \(clock.isRight ? "right now" : "not confirmed")", "band")
            // The alarm on the band follows this clock.
            onReady?()
            startHistory()
        } else {
            downloadOnConnect()
        }
    }

    /// A band that comes in and out of reach all day doesn't download every time: in the background its memory can wait.
    private func downloadOnConnect() {
        guard isQuiet, !BandPower.isDownloadDue(last: lastHistoryEnd, now: Date(), isOpen: false, batteryPercent: status.batteryPercent,
                                                isCharging: status.isCharging, isListening: Self.soundIsPlaying) else {
            startHistory()
            return
        }
        log.note("history: can wait")
    }

    // MARK: - Broadcast left on

    /// Your switch says off: make sure the band agrees. After the download, so nothing else waits for it.
    private func checkBroadcast() {
        guard !broadcastOnConnect, broadcastCheck.result == nil, !broadcastCheck.isRunning, isReady, !flashOwnsLink else { return }
        broadcastCheck.start(now: Date()) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        broadcastWatch?.cancel()
        broadcastWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self, self.broadcastCheck.isRunning else { return }
                self.updateBroadcast { $0.checkTimeout(now: Date(), send: $1) }
            }
        }
    }

    private func updateBroadcast(_ step: (inout BroadcastCheck, BroadcastCheck.Send) -> Void) {
        guard broadcastCheck.isRunning else { return }
        step(&broadcastCheck) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        guard let result = broadcastCheck.result else { return }
        broadcastWatch?.cancel()
        log.note("broadcast left on? \(result)")
        // No clear answer: the log keeps what it knew.
        if result != .unknown { batteryLog.broadcast(result == .stillOn, at: Date(), calendar: .current) }
        if result == .switchedOff || result == .stillOn { AppLog.info("Broadcast was left on: \(result)", "band") }
    }

    // MARK: - History (the band's own memory)

    /// Asks the band for everything it stored. Locked firmware says no (or nothing): then Umbra stays on live data.
    /// While the clock is being checked this does nothing: the check starts the download itself when it's done.
    func startHistory() {
        guard status.connection == .connected, !history.isRunning, !clock.isChecking,
              !flashOwnsLink, !firmwareUnresolved else { return }
        historyRetry?.cancel()
        history.start(now: Date()) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        guard history.isRunning else {
            log.note("history: could not start")
            return
        }
        isListening = Self.soundIsPlaying
        isGentle = (isQuiet || isListening) && !gentleFailed
        log.note("history: asking the band\(isGentle ? ", gently" : "")")
        lastHistoryStart = Date()
        partStart = Date()
        streamWasOff = false
        isDownloadingHistory = true
        historyReadings = 0
        historyWatch?.cancel()
        historyWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                self.history.checkTimeout(now: Date())
                if !self.history.isRunning {
                    self.historyFinished()
                    return
                }
            }
        }
    }

    private func receiveHistory(_ frame: WhoopFrame) {
        guard history.isRunning else { return }
        let send: HistorySync.Send = { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        if let chunk = history.receive(frame, now: Date(), send: send) {
            let saved = (chunk.samples.isEmpty && chunk.body.isEmpty) || (onHistory?(chunk.samples, chunk.body) ?? false)
            historyReadings = history.samplesReceived
            if chunk.missing > 0 {
                // The band frees this part next, so every byte that did arrive goes to disk first.
                raw?.flush()
                log.note("history: \(chunk.missing) packets never arrived, moving on")
                AppLog.error("History: \(chunk.missing) packets of a chunk never arrived, moving on", "band")
            }
            if saved, chunk.canAcknowledge {
                downloaded(upTo: chunk.newest)
                acknowledge()
            } else if !saved {
                // Not saved means no ack: the band keeps the data and sends it again next time.
                history.cancel(reason: "not saved: the band's clock may be wrong, or this iPhone is full")
            }
        }
        if !history.isRunning { historyFinished() }
    }

    /// Tells the band that this part is saved. It starts on the next one right away, so a gentle download waits a moment first.
    private func acknowledge() {
        let send: HistorySync.Send = { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        guard isGentle else {
            history.acknowledge(now: Date(), send: send)
            return
        }
        let pause = BandPower.breather(after: Date().timeIntervalSince(partStart))
        breather?.cancel()
        breather = Task { [weak self] in
            try? await Task.sleep(for: .seconds(pause))
            guard !Task.isCancelled, let self, self.history.isRunning else { return }
            self.partStart = Date()
            self.history.acknowledge(now: Date(), send: send)
            if !self.history.isRunning { self.historyFinished() }
        }
    }

    /// The band sends its oldest data first, so everything up to this record is on the phone.
    private func downloaded(upTo newest: Date?) {
        guard let newest, newest <= Date().addingTimeInterval(60) else { return }
        newestStored = max(newest, newestStored ?? .distantPast)
        let time = min(newest, Date())
        if time > (latestSync ?? status.lastSync ?? .distantPast) { markSynced(time) }
    }

    private func historyFinished() {
        guard isDownloadingHistory else { return }
        historyWatch?.cancel()
        historyWatch = nil
        breather?.cancel()
        isDownloadingHistory = false
        let outcome = history.outcome
        // Not when the band just went out of reach: that has nothing to do with the pauses.
        if case .failed = outcome { gentleFailed = isGentle && isReady } else { gentleFailed = false }
        historyUpToDate = outcome == .completed || outcome == .locked
        if case .failed(let reason) = outcome { historyProblem = reason } else { historyProblem = nil }
        let access = historyAccess.after(outcome, chunksSaved: history.chunksSaved)
        if access != historyAccess {
            historyAccess = access
            UserDefaults.standard.set(access.rawValue, forKey: Self.historyAccessKey)
        }
        // The band has freed this memory, and in the background iOS may pause or close Umbra any moment now.
        if history.chunksSaved > 0 { raw?.flushSoon() }
        log.note("history: \(outcome), \(history.chunksSaved) chunks, \(history.samplesReceived) readings")
        AppLog.info("History sync \(outcome): \(history.chunksSaved) chunks, \(history.samplesReceived) readings", "band")
        if history.chunksSaved > 0 {
            bandUse.downloaded(at: Date())
            batteryLog.downloaded(at: Date(), calendar: .current)
            onDownload?(lastHistoryStart.map { Date().timeIntervalSince($0) } ?? 0, isListening)
        }
        if historyUpToDate {
            lastHistoryEnd = Date()
            historyRetries = 0
            if outcome == .completed {
                markSynced(Date())
                saveSyncTime()
            }
        } else {
            retryHistorySoon()
        }
        updateLiveStream()
        checkBroadcast()
    }

    /// Live heart rate costs the band battery, so it's only on when it's needed (see `BandPower`).
    /// `isNewLink`: say it out loud, also when it's off. The band or iOS may remember something else.
    private func updateLiveStream(isNewLink: Bool = false) {
        guard isReady, status.connection == .connected, !flashOwnsLink else { return }
        let download: BandPower.Download = historyUpToDate ? .complete : historyRetries > 0 ? .failed(historyRetries) : .pending
        // After a firmware install with an unknown result nothing is downloaded.
        let needed = BandPower.needsLiveStream(isWatched: !isQuiet && showsLive,
                                               memoryWorks: historyAccess == .available && !firmwareUnresolved,
                                               download: download, newestStored: newestStored, now: Date())
        guard needed != streamIsOn || isNewLink,
              sendCommand(.toggleRealtimeHR, needed ? WhoopFrame.defaultCommandArguments : [0x00]) != nil else { return }
        streamIsOn = needed
        noteLive(needed)
        // The band sends every heartbeat on the standard heart rate channel too. Both have to stop.
        if let band, let heartRateCharacteristic { band.setNotifyValue(needed, for: heartRateCharacteristic) }
        if !needed {
            streamWasOff = true
            // An old number doesn't wait for you on Home.
            if liveHeartRate != nil { liveHeartRate = nil }
        }
        log.note("live heart rate \(needed ? "on" : "off")")
    }

    private func noteLive(_ isOn: Bool) {
        bandUse.live(isOn, at: Date())
        batteryLog.live(isOn, at: Date(), calendar: .current)
    }

    /// A download that broke off is tried again after 30 s, 1, 2, 4 and 8 minutes, instead of
    /// waiting (orange) for the next regular check.
    private func retryHistorySoon() {
        guard status.connection == .connected, !flashOwnsLink, historyRetries < 5 else { return }
        let delay = 30 * (1 << historyRetries)
        historyRetries += 1
        historyRetry?.cancel()
        historyRetry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.startHistory()
        }
    }

    private func stopHistory(reason: String) {
        historyTimer?.cancel()
        historyTimer = nil
        historyRetry?.cancel()
        history.cancel(reason: reason)
        historyFinished()
    }

    // MARK: - Firmware (install a user-supplied image)

    /// Whether a flash could start right now: band connected and set up, with an acknowledged
    /// (write-with-response) command channel.
    var canFlash: Bool {
        status.connection == .connected && isReady
            && commandCharacteristic?.properties.contains(.write) == true
    }

    /// Battery level, but only when it was read on this connection.
    private var flashBatteryPercent: Double? { batteryReadThisLink ? status.batteryPercent : nil }

    /// Why a flash of this image can't start now, or `.none`.
    func firmwareBlocker(imageBytes: Int) -> FirmwareFlash.Blocker {
        FirmwareFlash.blocker(imageBytes: imageBytes, batteryPercent: flashBatteryPercent,
                              canFlash: canFlash, unresolved: firmwareUnresolved)
    }

    /// Begin staging a user-supplied firmware image onto the band. Does not install it: that waits
    /// for `commitFirmware()` after the user confirms. Takes the link: nothing else writes meanwhile.
    func startFirmwareFlash(image: [UInt8]) {
        guard !firmware.isActive else { return }
        if let reason = firmwareBlocker(imageBytes: image.count).reason {
            firmwareOutcome = .rejected(reason)
            return
        }
        // First take the link: stopping the download would otherwise plan a retry or switch the live stream.
        flashOwnsLink = true
        stopHistory(reason: "firmware flash")
        UIApplication.shared.isIdleTimerDisabled = true
        firmwareCancelling = false
        firmware = FirmwareFlash()
        firmware.start(image: image, batteryPercent: flashBatteryPercent, canFlash: canFlash,
                       unresolved: firmwareUnresolved, now: Date(), send: firmwareSend)
        log.note("firmware: start \(image.count) bytes → \(firmware.outcome)")
        AppLog.info("Firmware flash started (\(image.count) bytes)", "band")
        firmwareChanged()
        if firmware.isActive { startFirmwareWatch() }
    }

    /// Install the staged, verified image. The UI calls this only after the user confirms.
    func commitFirmware() {
        firmware.commit(batteryPercent: flashBatteryPercent, now: Date(), send: firmwareSend)
        log.note("firmware: commit → \(firmware.outcome)")
        firmwareChanged()
    }

    /// Stop a flash before the install. A command in flight is answered first; at the verified
    /// pause it stops at once. Has no effect once the install was sent.
    func cancelFirmware() {
        firmware.cancel()
        firmwareChanged()
    }

    /// Clear a finished result so the screen is ready for another flash. Does nothing while a
    /// flash is active or an unknown install still has to be checked.
    func clearFirmwareResult() {
        guard !firmware.isActive, firmwareOutcome != .commitUnknown else { return }
        firmware = FirmwareFlash()
        firmwareOutcome = .idle
        firmwareProgress = 0
    }

    /// The user checked the band's firmware version after an install with an unknown result.
    /// The only way out of that state.
    func acknowledgeFirmwareUnresolved() {
        guard !firmware.isActive else { return }
        setFirmwareUnresolved(false)
        firmware = FirmwareFlash()
        firmwareOutcome = .idle
        firmwareProgress = 0
        // New firmware may have lost the band's clock, so check that before its memory.
        if status.connection == .connected { checkClock(); startHistoryTimer() }
    }

    private var firmwareSend: FirmwareFlash.Send {
        { [weak self] command, arguments in self?.sendFirmwareCommand(command, arguments) }
    }

    private func receiveFirmware(_ frame: WhoopFrame) {
        guard firmware.isActive else { return }
        firmware.receive(frame, now: Date(), send: firmwareSend)
        firmwareChanged()
    }

    /// Copies the flash state to the screen and, once it has ended, hands the link back.
    private func firmwareChanged() {
        firmwareOutcome = firmware.outcome
        firmwareProgress = firmware.progress
        firmwareCancelling = firmware.isCancelling
        if flashOwnsLink && !firmware.isActive { firmwareFinished() }
    }

    private func startFirmwareWatch() {
        firmwareWatch?.cancel()
        firmwareWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                self.firmware.checkTimeout(now: Date())
                self.firmwareChanged()
                if !self.firmware.isActive { return }
            }
        }
    }

    private func firmwareFinished() {
        firmwareWatch?.cancel()
        firmwareWatch = nil
        flashOwnsLink = false
        UIApplication.shared.isIdleTimerDisabled = false
        log.note("firmware: \(firmware.outcome)")
        AppLog.info("Firmware flash: \(firmware.outcome)", "band")
        switch firmware.outcome {
        case .commitUnknown:
            // Remembered across restarts: no new flash until the user has checked the band.
            setFirmwareUnresolved(true)
        case .rejected:
            // Nothing installed: the band runs what it had, so normal traffic can resume.
            if status.connection == .connected, !isUnpaired { startHistory(); startHistoryTimer() }
        case .committed:
            // The band may reboot to apply the image; leave it alone. The next connection
            // (or the regular timer) picks history back up.
            if status.connection == .connected, !isUnpaired { startHistoryTimer() }
        case .idle, .running, .verified, .committing:
            break
        }
    }

    private var currentBandKey: String? {
        band?.identifier.uuidString ?? UserDefaults.standard.string(forKey: Self.savedBandKey)
    }

    private func refreshFirmwareUnresolved() {
        let pending = UserDefaults.standard.stringArray(forKey: Self.firmwareUnresolvedKey) ?? []
        firmwareUnresolved = currentBandKey.map { pending.contains($0) } ?? false
    }

    private func setFirmwareUnresolved(_ unresolved: Bool, bandKey: String? = nil) {
        guard let key = bandKey ?? currentBandKey else {
            firmwareUnresolved = unresolved
            return
        }
        var pending = Set(UserDefaults.standard.stringArray(forKey: Self.firmwareUnresolvedKey) ?? [])
        if unresolved { pending.insert(key) } else { pending.remove(key) }
        UserDefaults.standard.set(Array(pending), forKey: Self.firmwareUnresolvedKey)
        firmwareUnresolved = unresolved
    }

    // MARK: - Finding the band

    private var provenBands: [String] {
        UserDefaults.standard.stringArray(forKey: Self.provenBandsKey) ?? []
    }

    /// Only when you ask for it. A real band proves itself again on the next connection.
    private func forgetSavedBand() {
        lastHistoryEnd = nil
        UserDefaults.standard.set(provenBands.filter { $0 != savedIdentifier }, forKey: Self.provenBandsKey)
        UserDefaults.standard.removeObject(forKey: Self.savedBandKey)
    }

    /// The device showed WHOOP's own service: this is the band to remember.
    private func remember(_ peripheral: CBPeripheral) {
        guard band?.identifier == peripheral.identifier else { return }
        let identifier = peripheral.identifier.uuidString
        if savedIdentifier != identifier { UserDefaults.standard.set(identifier, forKey: Self.savedBandKey) }
        if !provenBands.contains(identifier) {
            UserDefaults.standard.set(provenBands + [identifier], forKey: Self.provenBandsKey)
        }
    }

    /// Another heart rate device, like a chest strap: let go of it and search on.
    private func skip(_ peripheral: CBPeripheral) {
        log.note("not a WHOOP, searching on")
        skippedDevices.insert(peripheral.identifier)
        central?.cancelPeripheralConnection(peripheral)
        guard band?.identifier == peripheral.identifier else { return }
        band = nil
        findBand()
    }

    private func findBand() {
        guard let central, !isUnpaired else { return }
        status.connection = .searching

        if let saved = UserDefaults.standard.string(forKey: Self.savedBandKey),
           let identifier = UUID(uuidString: saved),
           let known = central.retrievePeripherals(withIdentifiers: [identifier]).first {
            connect(known)
            return
        }
        // The band is often already connected to iOS (bonded by the WHOOP app).
        if let connected = central.retrieveConnectedPeripherals(withServices: [whoopService])
            .first(where: { !skippedDevices.contains($0.identifier) }) {
            connect(connected)
            return
        }
        // Searching keeps the radio busy, so only while you're looking.
        guard !isQuiet else { return }
        central.scanForPeripherals(withServices: [whoopService, heartRateService])
        log.note("scanning")
    }

    private func connect(_ peripheral: CBPeripheral) {
        guard let central else { return }
        central.stopScan()
        band = peripheral
        peripheral.delegate = self
        status.connection = .connecting
        // No timeout: iOS keeps waiting until the band is in range, even in the background.
        let delay = BandPower.reconnectDelay(failures: linkFailures)
        central.connect(peripheral, options: delay > 0 ? [CBConnectPeripheralOptionStartDelayKey: delay] : nil)
        // Not its name: that can hold the serial number, and this log is made to be shared.
        log.note(delay > 0 ? "connecting in \(delay) s" : "connecting")
    }

    // MARK: - Incoming data

    private func handle(_ bytes: [UInt8], from characteristic: CBUUID) {
        bytesReceived += bytes.count
        let uuid = characteristic.uuidString.uppercased()
        let infoKey = DeviceInformation.characteristics[uuid]
        raw?.record(infoKey != nil ? .deviceInformation : RawArchive.Channel.forCharacteristic(uuid), bytes)
        if characteristic == heartRateMeasurement {
            guard let measurement = HeartRateMeasurement.parse(bytes) else { return }
            logHeartRate(measurement.beatsPerMinute, source: "standard")
            receiveHeartRate(measurement.beatsPerMinute, gaps: measurement.rrIntervalsMs, source: "Standard")
            return
        }
        if let infoKey {
            if let text = DeviceInformation.text(bytes) {
                deviceInfo[infoKey] = text
                log.note("info \(infoKey) \(infoKey == "serial" ? "(left out)" : text)")
            }
            return
        }
        if characteristic == batteryLevel {
            log.record("BATT", bytes)
            if let level = BatteryDecoder.decodeStandardLevel(bytes) {
                batteryReadThisLink = true
                applyBattery(BatteryUpdate(percentage: level))
            }
            return
        }
        guard notifyingWhoopCharacteristics.contains(characteristic) else { return }

        // A download is thousands of packets, and the raw archive keeps every byte of them already.
        if !(isDownloadingHistory && uuid == WhoopUUID.dataFromStrap) { log.record(String(uuid.prefix(8)), bytes) }
        var assembler = assemblers[characteristic] ?? FrameAssembler()
        let frames = assembler.feed(bytes)
        assemblers[characteristic] = assembler

        // In the background timers stand still; the band's own small messages wake Umbra up instead.
        if isQuiet, isReady { downloadIfDue() }

        for frame in frames {
            receiveFirmware(frame)
            updateClock { $0.receive(frame, now: Date(), send: $1) }
            let isOldEvent = history.isRunning && BatteryDecoder.isFromMemory(frame, now: Date())
            updateBroadcast { $0.receive(frame, now: Date(), send: $1) }
            receiveHistory(frame)
            if !isOldEvent, let update = BatteryDecoder.decode(frame) {
                if update.percentage != nil { batteryReadThisLink = true }
                applyBattery(update)
            }
            // Only live packets: records from the memory were already read in `receiveHistory`.
            if frame.packetType == .realtimeData, let sample = HeartSampleDecoder.decode(frame), sample.hasReading {
                logHeartRate(sample.heartRate, source: "whoop")
                receiveHeartRate(sample.heartRate, gaps: sample.rrIntervalsMs.map { Double($0) }, source: "WHOOP")
            }
            if let event = BandEvent(frame: frame) {
                log.note("event \(event.kind)")
            }
        }
    }

    private func receiveHeartRate(_ bpm: Int, gaps: [Double], source: String) {
        guard bpm > 0 else { return }
        let now = Date()
        // Both channels can send the same beat. The WHOOP stream (with beat gaps) wins while it's flowing,
        // so the line and live HRV don't count a beat twice.
        if source == "WHOOP" { lastWhoopLive = now }
        let whoopFlowing = lastWhoopLive.map { now.timeIntervalSince($0) < 5 } ?? false
        let isMain = source == "WHOOP" || !whoopFlowing
        if isMain, !isQuiet {
            if liveHeartRate != bpm { liveHeartRate = bpm }
            if liveSource != source { liveSource = source }
            recentLive.append(LivePoint(time: now, bpm: bpm))
        }
        if let first = recentLive.first, now.timeIntervalSince(first.time) > Self.liveWindow {
            recentLive.removeAll { now.timeIntervalSince($0.time) > Self.liveWindow }
        }
        if isMain, !isQuiet, !gaps.isEmpty {
            recentGaps.append(contentsOf: gaps)
            if recentGaps.count > 120 { recentGaps.removeFirst(recentGaps.count - 120) }
        }
        // Live data only counts as "synced" when nothing older is still waiting on the band.
        if !bandHasMore { markSynced(now) }
        // The second channel repeats the same beats: no need to save them twice.
        if isMain { onHeartRate?(bpm, gaps) }
    }

    /// Logs the first reading and then one every 30 seconds, so the packet log shows what arrives.
    private func logHeartRate(_ bpm: Int, source: String) {
        let now = Date()
        if let last = lastHeartRateLog[source], now.timeIntervalSince(last) < 30 { return }
        lastHeartRateLog[source] = now
        log.note("heart rate \(bpm) (\(source))")
    }

    /// Runs once per connection, when the WHOOP command channel has been found.
    private func didBecomeReady() {
        historyUpToDate = false
        historyRetries = 0
        status.connection = .connected
        endSettling()
        log.note("ready")
        batteryLog.connected(at: Date(), calendar: .current)
        send { WhoopFrame.command(.getBatteryLevel, sequence: $0) }
        // Ask for live heart rate on the WHOOP channel. On locked firmware the band answers but sends nothing.
        // Only when it's needed: in the background the band's memory comes first (see `BandPower`).
        streamIsOn = false
        updateLiveStream(isNewLink: true)
        if broadcastOnConnect || UserDefaults.standard.bool(forKey: Self.broadcastOffPendingKey) {
            setBroadcastHeartRate(broadcastOnConnect)
        }
        onReady?()
        // Every connection checks the band's clock and then its memory, and the memory again now and then (see `BandPower`).
        checkClock()
        startHistoryTimer()
    }

    private func downloadIfDue() {
        let last = [lastHistoryStart, lastHistoryEnd].compactMap { $0 }.max()
        guard !history.isRunning, BandPower.isDownloadDue(last: last, now: Date(), isOpen: !isQuiet, batteryPercent: status.batteryPercent,
                                                          isCharging: status.isCharging, isListening: Self.soundIsPlaying) else { return }
        startHistory()
    }

    /// iOS gives Umbra a moment in the background (at most half a minute): fetch what's new, if it's time.
    func backgroundRefresh() async {
        // iOS may just have started Umbra: the band needs a few seconds to come back.
        for _ in 0..<50 where !isReady && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard isReady else { return }
        downloadIfDue()
        for _ in 0..<75 where (clock.isChecking || isDownloadingHistory) && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// Everything that belonged to the connection stops and is forgotten.
    private func linkEnded() {
        saveSyncTime()
        onDisconnect?()
        status.connection = .disconnected
        status.isCharging = false
        if streamIsOn { noteLive(false) }
        streamIsOn = false
        broadcastWatch?.cancel()
        broadcastCheck = BroadcastCheck()
        clearLive()
        recentLive.removeAll()
        recentGaps.removeAll()
        liveSource = nil
        commandCharacteristic = nil
        heartRateCharacteristic = nil
        isReady = false
        clockWatch?.cancel()
        clockWatch = nil
        clock = BandClock()
        batteryReadThisLink = false
        if firmware.isActive {
            firmware.connectionLost()
            firmwareChanged()
        }
        stopHistory(reason: "disconnected")
    }

    /// Looks for new history while connected.
    private func startHistoryTimer() {
        historyTimer?.cancel()
        historyTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.historyCheckInterval)
                guard !Task.isCancelled, let self else { return }
                self.downloadIfDue()
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BandManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            switch central.state {
            case .poweredOn:
                if band == nil { findBand() } else if let band { connect(band) }
            case .poweredOff, .unauthorized, .unsupported:
                endSettling()
                // Switching Bluetooth off cuts the link, and iOS doesn't always report that separately.
                if isReady { linkEnded() }
                status.connection = .bluetoothOff
            default:
                break
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        MainActor.assumeIsolated {
            if !isUnpaired, let restored = (dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral])?.first {
                band = restored
                restored.delegate = self
                log.note("restored after relaunch")
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        MainActor.assumeIsolated {
            guard !skippedDevices.contains(peripheral.identifier) else { return }
            connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        AppLog.info("Band connected", "band")
        MainActor.assumeIsolated {
            log.note("connected")
            linkStart = Date()
            isReady = false
            batteryReadThisLink = false
            refreshFirmwareUnresolved()
            assemblers.removeAll()
            peripheral.discoverServices([heartRateService, batteryService, whoopService, deviceInformationService])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        AppLog.error("Band failed to connect: \(error?.localizedDescription ?? "no reason")", "band")
        MainActor.assumeIsolated {
            log.note("connect failed: \(error?.localizedDescription ?? "unknown")")
            linkFailures += 1
            status.connection = .disconnected
            connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        AppLog.info("Band disconnected\(error.map { ": \($0.localizedDescription)" } ?? "")", "band")
        MainActor.assumeIsolated {
            log.note("disconnected: \(error?.localizedDescription ?? "by request")")
            // Umbra let go of this one itself and is already searching on.
            guard !skippedDevices.contains(peripheral.identifier) else { return }
            linkEnded()
            if let start = linkStart {
                linkFailures = Date().timeIntervalSince(start) < BandPower.shortLink ? linkFailures + 1 : 0
                linkStart = nil
            }
            guard band?.identifier == peripheral.identifier else { return }
            guard central.state == .poweredOn else {
                // Connecting is only possible again once Bluetooth is back on.
                status.connection = .bluetoothOff
                return
            }
            beginSettling()
            connect(peripheral)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BandManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            if let error { log.note("services error: \(error.localizedDescription)") }
            let services = peripheral.services ?? []
            if services.contains(where: { $0.uuid == whoopService }) {
                remember(peripheral)
            } else if !provenBands.contains(peripheral.identifier.uuidString) {
                // Never seen as a WHOOP: nothing is read from it, so its heart rate can't end up in your data.
                if error == nil { skip(peripheral) }
                return
            }
            for service in services {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            if let error { log.note("characteristics error: \(error.localizedDescription)") }
            for characteristic in service.characteristics ?? [] {
                let uuid = characteristic.uuid
                if uuid == heartRateMeasurement { heartRateCharacteristic = characteristic }
                if uuid == heartRateMeasurement {
                    // Once the band is ready, `updateLiveStream` decides.
                    peripheral.setNotifyValue(!isReady || streamIsOn, for: characteristic)
                } else if notifyingWhoopCharacteristics.contains(uuid) {
                    peripheral.setNotifyValue(true, for: characteristic)
                } else if uuid == batteryLevel {
                    if characteristic.properties.contains(.read) { peripheral.readValue(for: characteristic) }
                    if characteristic.properties.contains(.notify) { peripheral.setNotifyValue(true, for: characteristic) }
                } else if service.uuid == deviceInformationService, characteristic.properties.contains(.read) {
                    peripheral.readValue(for: characteristic)
                } else if uuid == commandToStrap {
                    commandCharacteristic = characteristic
                }
            }
            if service.uuid == whoopService, commandCharacteristic != nil, !isReady {
                isReady = true
                didBecomeReady()
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if let error {
                // "Insufficient authentication" here means the band is not bonded with this iPhone.
                log.note("subscribe \(characteristic.uuid.uuidString) failed: \(error.localizedDescription)")
            } else if characteristic.isNotifying {
                log.note("listening on \(characteristic.uuid.uuidString.prefix(8))")
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            guard error == nil, let data = characteristic.value else { return }
            handle([UInt8](data), from: characteristic.uuid)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if let error {
                log.note("write failed: \(error.localizedDescription)")
                if flashOwnsLink {
                    firmware.writeFailed()
                    firmwareChanged()
                }
            }
        }
    }
}
