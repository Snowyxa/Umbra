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
    private(set) var lastBeatGapsMs: [Double] = []
    private(set) var deviceName: String?
    /// Firmware, model, serial… from the standard Device Information service.
    private(set) var deviceInfo: [String: String] = [:]
    private(set) var isSyncing = false

    /// Called for every heart-rate reading (bpm, beat gaps in ms).
    var onHeartRate: ((Int, [Double]) -> Void)?

    let log: PacketLog

    private var central: CBCentralManager?
    private var band: CBPeripheral?
    private var commandCharacteristic: CBCharacteristic?
    private var assemblers: [CBUUID: FrameAssembler] = [:]
    private var sequencer = CommandSequencer()

    private static let restoreIdentifier = "app.umbra.band-central"
    private static let savedBandKey = "umbra.savedBandIdentifier"
    private static let lastSyncKey = "umbra.lastSync"
    private static let unpairedKey = "umbra.unpaired"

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
        for _ in 0..<20 where status.lastSync == before {
            try? await Task.sleep(for: .milliseconds(100))
        }
        isSyncing = false
    }

    /// Lets gym machines and other apps read heart rate straight from the band.
    func setBroadcastHeartRate(_ enabled: Bool) {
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
        status.connection = .disconnected
        status.liveHeartRate = nil
        log.note("unpaired")
    }

    /// Sends one command frame to the band.
    func send(_ makeFrame: (UInt8) -> WhoopFrame?) {
        guard let band, let characteristic = commandCharacteristic, let frame = makeFrame(sequencer.take()) else {
            log.note("command skipped: band not ready")
            return
        }
        let bytes = frame.encoded()
        log.record("TX", bytes)
        let type: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        band.writeValue(Data(bytes), for: characteristic, type: type)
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
            receiveHeartRate(measurement.beatsPerMinute, gaps: measurement.rrIntervalsMs)
            return
        }
        if let key = DeviceInformation.characteristics[characteristic.uuidString.uppercased()] {
            if let text = DeviceInformation.text(bytes) { deviceInfo[key] = text }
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
            if let update = BatteryDecoder.decode(frame) {
                status = status.applying(update)
            }
            if let sample = HeartSampleDecoder.decode(frame), sample.hasReading, sample.timestamp == nil {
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
        if !gaps.isEmpty { lastBeatGapsMs = gaps }
        onHeartRate?(bpm, gaps)
    }

    private func didBecomeReady() {
        status.connection = .connected
        log.note("ready")
        send { WhoopFrame.command(.getBatteryLevel, sequence: $0) }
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
        MainActor.assumeIsolated {
            log.note("connected")
            assemblers.removeAll()
            peripheral.discoverServices([heartRateService, batteryService, whoopService, deviceInformationService])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            log.note("connect failed: \(error?.localizedDescription ?? "unknown")")
            status.connection = .disconnected
            connect(peripheral)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            log.note("disconnected: \(error?.localizedDescription ?? "by request")")
            status.connection = .disconnected
            status.liveHeartRate = nil
            commandCharacteristic = nil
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
            if service.uuid == whoopService || service.uuid == heartRateService {
                didBecomeReady()
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if let error {
                // "Insufficient authentication" here means the band is not bonded with this iPhone.
                log.note("subscribe \(characteristic.uuid.uuidString) failed: \(error.localizedDescription)")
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
