import CoreBluetooth
import Foundation
import Observation
import UmbraKit

/// Talks to the WHOOP 5.0 band over Bluetooth.
///
/// Iteration 1 reads: live heart rate (+ beat gaps), battery and band events.
/// It keeps reconnecting by itself, also while Umbra is in the background.
@MainActor
@Observable
final class BandManager: NSObject {
    private(set) var status = BandStatus()
    private(set) var deviceName: String?
    /// Firmware, model, serial… from the standard Device Information service.
    private(set) var deviceInfo: [String: String] = [:]
    private(set) var isSyncing = false

    /// Called for every heart-rate reading (bpm, beat gaps in ms).
    var onHeartRate: ((Int, [Double]) -> Void)?
    /// Called with each downloaded history chunk. Must save it before returning true:
    /// the band frees that memory right after.
    var onHistory: (([HeartSample]) -> Bool)?

    /// Whether the band lets Umbra download its memory. Checked again on every connection,
    /// so going back to firmware that allows it starts syncing by itself.
    private(set) var historyAccess = HistoryAccess(rawValue: UserDefaults.standard.string(forKey: "umbra.historyAccess") ?? "") ?? .unknown
    /// True while history is downloading.
    private(set) var isDownloadingHistory = false
    /// Heart readings downloaded in the current run.
    private(set) var historyReadings = 0

    /// Where a firmware flash is, for the Settings screen. `.idle` when nothing is happening.
    private(set) var firmwareOutcome: FirmwareFlash.Outcome = .idle
    /// Upload progress for the firmware image, 0...1.
    private(set) var firmwareProgress: Double = 0

    let log: PacketLog

    private var central: CBCentralManager?
    private var band: CBPeripheral?
    private var commandCharacteristic: CBCharacteristic?
    private var assemblers: [CBUUID: FrameAssembler] = [:]
    private var sequencer = CommandSequencer()
    @ObservationIgnored private var history = HistorySync()
    @ObservationIgnored private var historyWatch: Task<Void, Never>?
    @ObservationIgnored private var historyTimer: Task<Void, Never>?
    @ObservationIgnored private var firmware = FirmwareFlash()
    @ObservationIgnored private var firmwareWatch: Task<Void, Never>?
    /// While connected, look for new history this often (the band also records when the phone is away).
    private static let historyInterval: Duration = .seconds(30 * 60)
    private static let historyAccessKey = "umbra.historyAccess"

    private static let restoreIdentifier = "app.umbra.band-central"
    private static let savedBandKey = "umbra.savedBandIdentifier"
    private static let lastSyncKey = "umbra.lastSync"
    private static let unpairedKey = "umbra.unpaired"
    private var isReady = false
    /// Set by the app from the "Broadcast heart rate" switch; re-sent on every connection.
    var broadcastOnConnect = false
    private var lastHeartRateLog: [String: Date] = [:]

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
        if let saved = UserDefaults.standard.object(forKey: Self.lastSyncKey) as? Date {
            status.lastSync = saved
        }
    }

    /// The band's Bluetooth identifier on this iPhone, used as the device ID when no serial is available.
    var savedIdentifier: String? {
        UserDefaults.standard.string(forKey: Self.savedBandKey)
    }

    /// Pull-to-sync: ask the band for fresh data and wait briefly for it to arrive.
    func syncNow() async {
        guard status.connection == .connected else {
            reconnect()
            return
        }
        isSyncing = true
        let before = status.lastSync
        send { WhoopFrame.command(.getBatteryLevel, sequence: $0) }
        startHistory()
        for _ in 0..<20 where status.lastSync == before && !isDownloadingHistory {
            try? await Task.sleep(for: .milliseconds(100))
        }
        // Stay on "Syncing…" while history downloads (at most two minutes, then it carries on in the background).
        for _ in 0..<1200 where isDownloadingHistory {
            try? await Task.sleep(for: .milliseconds(100))
        }
        isSyncing = false
    }

    /// Lets gym machines and other apps read heart rate straight from the band.
    func setBroadcastHeartRate(_ enabled: Bool) {
        broadcastOnConnect = enabled
        send { DeviceInformation.broadcastFrame(enabled: enabled, sequence: $0) }
        log.note("broadcast heart rate \(enabled ? "on" : "off")")
    }

    /// Creates the Bluetooth manager. iOS shows the Bluetooth permission prompt the first time.
    func start() {
        guard central == nil else { return }
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier]
        )
    }

    func reconnect() {
        guard let central, central.state == .poweredOn, !isUnpaired else { return }
        if let band {
            central.cancelPeripheralConnection(band)
        }
        band = nil
        findBand()
    }

    /// Forget the remembered band and look for one again (the nearest WHOOP wins).
    func pairNew() {
        UserDefaults.standard.removeObject(forKey: Self.savedBandKey)
        isUnpaired = false
        UserDefaults.standard.set(false, forKey: Self.unpairedKey)
        log.note("pairing a new band")
        reconnect()
    }

    /// Disconnect and forget the band. Recorded data stays on the phone.
    func unpair() {
        isUnpaired = true
        UserDefaults.standard.set(true, forKey: Self.unpairedKey)
        UserDefaults.standard.removeObject(forKey: Self.savedBandKey)
        let old = band
        band = nil
        commandCharacteristic = nil
        if let central {
            central.stopScan()
            if let old { central.cancelPeripheralConnection(old) }
        }
        deviceInfo = [:]
        if firmware.isActive { cancelFirmware() }
        stopHistory(reason: "unpaired")
        status.connection = .disconnected
        status.liveHeartRate = nil
        log.note("unpaired")
    }

    /// Sends one command frame to the band.
    func send(_ makeFrame: (UInt8) -> WhoopFrame?) {
        guard band != nil, commandCharacteristic != nil, let frame = makeFrame(sequencer.take()) else {
            log.note("command skipped: band not ready")
            return
        }
        write(frame)
    }

    /// Sends a command and returns its sequence number (nil when the band isn't ready).
    private func sendCommand(_ command: WhoopCommand, _ arguments: [UInt8]) -> UInt8? {
        guard band != nil, commandCharacteristic != nil else {
            log.note("command skipped: band not ready")
            return nil
        }
        let sequence = sequencer.take()
        write(.command(command, sequence: sequence, arguments: arguments))
        return sequence
    }

    private func write(_ frame: WhoopFrame) {
        guard let band, let characteristic = commandCharacteristic else { return }
        let bytes = frame.encoded()
        log.record("TX", bytes)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        band.writeValue(Data(bytes), for: characteristic, type: type)
    }

    // MARK: - History (the band's own memory)

    /// Asks the band for everything it stored. Locked firmware says no (or nothing): then Umbra stays on live data.
    func startHistory() {
        guard status.connection == .connected, !history.isRunning, !firmware.isActive else { return }
        history.start(now: Date()) { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        guard history.isRunning else {
            log.note("history: could not start")
            return
        }
        log.note("history: asking the band")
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
            let saved = chunk.samples.isEmpty || (onHistory?(chunk.samples) ?? false)
            historyReadings = history.samplesReceived
            if saved, chunk.canAcknowledge {
                history.acknowledge(now: Date(), send: send)
            } else if !saved {
                // Not saved means no ack: the band keeps the data and sends it again next time.
                history.cancel(reason: "could not save")
            }
            if !chunk.samples.isEmpty {
                status.lastSync = Date()
                UserDefaults.standard.set(status.lastSync, forKey: Self.lastSyncKey)
            }
        }
        if !history.isRunning { historyFinished() }
    }

    private func historyFinished() {
        guard isDownloadingHistory else { return }
        historyWatch?.cancel()
        historyWatch = nil
        isDownloadingHistory = false
        let outcome = history.outcome
        historyAccess = historyAccess.after(outcome, chunksSaved: history.chunksSaved)
        UserDefaults.standard.set(historyAccess.rawValue, forKey: Self.historyAccessKey)
        log.note("history: \(outcome), \(history.chunksSaved) chunks, \(history.samplesReceived) readings")
        AppLog.info("History sync \(outcome): \(history.chunksSaved) chunks, \(history.samplesReceived) readings", "band")
    }

    private func stopHistory(reason: String) {
        historyTimer?.cancel()
        historyTimer = nil
        history.cancel(reason: reason)
        historyFinished()
    }

    // MARK: - Firmware (install a user-supplied image)

    /// Whether a flash could start right now: band connected with its command channel ready.
    var canFlash: Bool { status.connection == .connected && commandCharacteristic != nil }

    /// Why a flash of this image can't start now, or `.none`.
    func firmwareBlocker(imageBytes: Int) -> FirmwareFlash.Blocker {
        FirmwareFlash.blocker(imageBytes: imageBytes, batteryPercent: status.batteryPercent, canFlash: canFlash)
    }

    /// Begin staging a user-supplied firmware image onto the band. Does not install it: that waits
    /// for `commitFirmware()` after the user confirms. Pauses history so the channel is ours.
    func startFirmwareFlash(image: [UInt8]) {
        guard !firmware.isActive else { return }
        stopHistory(reason: "firmware flash")
        historyTimer?.cancel()
        historyTimer = nil
        let send: FirmwareFlash.Send = { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        firmware = FirmwareFlash()
        firmware.start(image: image, batteryPercent: status.batteryPercent, canFlash: canFlash, now: Date(), send: send)
        firmwareOutcome = firmware.outcome
        firmwareProgress = firmware.progress
        log.note("firmware: start \(image.count) bytes → \(firmware.outcome)")
        AppLog.info("Firmware flash started (\(image.count) bytes)", "band")
        startFirmwareWatch()
    }

    /// Install the staged, verified image. The UI calls this only after the user confirms.
    func commitFirmware() {
        let send: FirmwareFlash.Send = { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        firmware.commit(now: Date(), send: send)
        firmwareOutcome = firmware.outcome
        log.note("firmware: commit → \(firmware.outcome)")
    }

    /// Stop a flash before the install.
    func cancelFirmware() {
        firmware.cancel(reason: "cancelled by user")
        firmwareOutcome = firmware.outcome
        firmwareFinished()
    }

    /// Clear a finished result (installed / unknown / rejected) so the screen is ready for another flash.
    /// Does nothing while a flash is still active.
    func clearFirmwareResult() {
        guard !firmware.isActive else { return }
        firmware = FirmwareFlash()
        firmwareOutcome = .idle
        firmwareProgress = 0
    }

    private func receiveFirmware(_ frame: WhoopFrame) {
        guard firmware.isActive else { return }
        let send: FirmwareFlash.Send = { [weak self] command, arguments in self?.sendCommand(command, arguments) }
        firmware.receive(frame, now: Date(), send: send)
        firmwareOutcome = firmware.outcome
        firmwareProgress = firmware.progress
        if !firmware.isActive { firmwareFinished() }
    }

    private func startFirmwareWatch() {
        firmwareWatch?.cancel()
        firmwareWatch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                self.firmware.checkTimeout(now: Date())
                self.firmwareOutcome = self.firmware.outcome
                self.firmwareProgress = self.firmware.progress
                if !self.firmware.isActive {
                    self.firmwareFinished()
                    return
                }
            }
        }
    }

    private func firmwareFinished() {
        firmwareWatch?.cancel()
        firmwareWatch = nil
        firmwareProgress = firmware.progress
        log.note("firmware: \(firmware.outcome)")
        AppLog.info("Firmware flash: \(firmware.outcome)", "band")
        // Pick history back up (unless we're left in a state the user still has to resolve).
        if status.connection == .connected, firmwareOutcome != .commitUnknown {
            startHistory()
        }
    }

    // MARK: - Finding the band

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
        if let connected = central.retrieveConnectedPeripherals(withServices: [whoopService, heartRateService]).first {
            connect(connected)
            return
        }
        central.scanForPeripherals(withServices: [whoopService, heartRateService])
        log.note("scanning")
    }

    private func connect(_ peripheral: CBPeripheral) {
        guard let central else { return }
        central.stopScan()
        band = peripheral
        deviceName = peripheral.name
        peripheral.delegate = self
        status.connection = .connecting
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.savedBandKey)
        // No timeout: iOS keeps waiting until the band is in range, even in the background.
        central.connect(peripheral)
        log.note("connecting to \(peripheral.name ?? peripheral.identifier.uuidString)")
    }

    // MARK: - Incoming data

    private func handle(_ bytes: [UInt8], from characteristic: CBUUID) {
        if characteristic == heartRateMeasurement {
            guard let measurement = HeartRateMeasurement.parse(bytes) else { return }
            logHeartRate(measurement.beatsPerMinute, source: "standard")
            receiveHeartRate(measurement.beatsPerMinute, gaps: measurement.rrIntervalsMs)
            return
        }
        if let key = DeviceInformation.characteristics[characteristic.uuidString.uppercased()] {
            if let text = DeviceInformation.text(bytes) {
                deviceInfo[key] = text
                log.note("info \(key) \(text)")
            }
            return
        }
        if characteristic == batteryLevel {
            log.record("BATT", bytes)
            if let level = BatteryDecoder.decodeStandardLevel(bytes) {
                status = status.applying(BatteryUpdate(percentage: level))
            }
            return
        }
        guard notifyingWhoopCharacteristics.contains(characteristic) else { return }

        log.record(String(characteristic.uuidString.prefix(8)), bytes)
        var assembler = assemblers[characteristic] ?? FrameAssembler()
        let frames = assembler.feed(bytes)
        assemblers[characteristic] = assembler

        for frame in frames {
            receiveFirmware(frame)
            receiveHistory(frame)
            if let update = BatteryDecoder.decode(frame) {
                status = status.applying(update)
            }
            if let sample = HeartSampleDecoder.decode(frame), sample.hasReading, sample.timestamp == nil {
                logHeartRate(sample.heartRate, source: "whoop")
                receiveHeartRate(sample.heartRate, gaps: sample.rrIntervalsMs.map { Double($0) })
            }
            if let event = BandEvent(frame: frame) {
                log.note("event \(event.kind)")
            }
        }
    }

    private func receiveHeartRate(_ bpm: Int, gaps: [Double]) {
        guard bpm > 0 else { return }
        status.liveHeartRate = bpm
        let now = Date()
        if (status.lastSync.map { now.timeIntervalSince($0) } ?? .infinity) > 30 {
            UserDefaults.standard.set(now, forKey: Self.lastSyncKey)
        }
        status.lastSync = now
        onHeartRate?(bpm, gaps)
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
        status.connection = .connected
        log.note("ready")
        send { WhoopFrame.command(.getBatteryLevel, sequence: $0) }
        // Ask for live heart rate on the WHOOP channel. On locked firmware the band answers but sends nothing.
        send { WhoopFrame.command(.toggleRealtimeHR, sequence: $0) }
        if broadcastOnConnect {
            send { DeviceInformation.broadcastFrame(enabled: true, sequence: $0) }
        }
        // Every connection checks the band's memory again, and again every 30 minutes while connected.
        startHistory()
        historyTimer?.cancel()
        historyTimer = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.historyInterval)
                guard !Task.isCancelled else { return }
                self?.startHistory()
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
            connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        AppLog.info("Band connected", "band")
        MainActor.assumeIsolated {
            log.note("connected")
            isReady = false
            assemblers.removeAll()
            peripheral.discoverServices([heartRateService, batteryService, whoopService, deviceInformationService])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        AppLog.error("Band failed to connect: \(error?.localizedDescription ?? "no reason")", "band")
        MainActor.assumeIsolated {
            log.note("connect failed: \(error?.localizedDescription ?? "unknown")")
            status.connection = .disconnected
            connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        AppLog.info("Band disconnected\(error.map { ": \($0.localizedDescription)" } ?? "")", "band")
        MainActor.assumeIsolated {
            log.note("disconnected: \(error?.localizedDescription ?? "by request")")
            status.connection = .disconnected
            status.liveHeartRate = nil
            commandCharacteristic = nil
            isReady = false
            if firmware.isActive {
                firmware.connectionLost()
                firmwareOutcome = firmware.outcome
                firmwareFinished()
            }
            stopHistory(reason: "disconnected")
            if band?.identifier == peripheral.identifier {
                connect(peripheral)
            }
        }
    }
}

// MARK: - CBPeripheralDelegate

extension BandManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            if let error { log.note("services error: \(error.localizedDescription)") }
            for service in peripheral.services ?? [] {
                peripheral.discoverCharacteristics(nil, for: service)
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            if let error { log.note("characteristics error: \(error.localizedDescription)") }
            for characteristic in service.characteristics ?? [] {
                let uuid = characteristic.uuid
                if uuid == heartRateMeasurement || notifyingWhoopCharacteristics.contains(uuid) {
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
            if let error { log.note("write failed: \(error.localizedDescription)") }
        }
    }
}
