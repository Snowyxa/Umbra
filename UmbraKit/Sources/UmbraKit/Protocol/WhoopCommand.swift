/// Command numbers the band understands (third byte of a command payload).
/// Source: Dofek WHOOP BLE protocol notes and WhoopBLE (MIT), see docs/ACKNOWLEDGEMENTS.md.
public enum WhoopCommand: UInt8, CaseIterable, Sendable {
    case linkValid = 0x01
    case getMaxProtocolVersion = 0x02
    case toggleRealtimeHR = 0x03
    case reportVersionInfo = 0x07
    case setClock = 0x0A
    case getClock = 0x0B
    case toggleGenericHRProfile = 0x0E
    case runHapticPatternMaverick = 0x13
    case abortHistoricalTransmits = 0x14
    case sendHistoricalData = 0x16
    case historicalDataResult = 0x17
    case getBatteryLevel = 0x1A
    case getDataRange = 0x22
    case getHelloHarvard = 0x23
    case setAlarm = 0x42
    case readAlarm = 0x43
    case clearAlarm = 0x45
    case runHapticsPattern = 0x4F
    case startRawData = 0x51
    case stopRawData = 0x52
    /// Firmware update: ask the band to check the image already staged on it.
    case firmwareVerifyImage = 0x53
    case getBodyLocationAndStatus = 0x54
    case getExtendedBatteryInfo = 0x62
    case toggleIMUModeHistorical = 0x69
    case toggleIMUMode = 0x6A
    case toggleOpticalMode = 0x6C
    /// Settings the band remembers, by name (see `BroadcastCheck`).
    case setDeviceConfigValue = 0x77
    case getDeviceConfigValue = 0x79
    case stopHaptics = 0x7A
    case selectWrist = 0x7B
    /// Firmware update: begin receiving a new image (destructive; see FirmwareFlash).
    case firmwareStartLoad = 0x8E
    /// Firmware update: one block of the image (offset + bytes).
    case firmwareLoadData = 0x8F
    /// Firmware update: install the staged, verified image (the commit; destructive).
    case firmwareProcessImage = 0x90
    case getHello = 0x91
}

/// First byte of every payload: what kind of packet this is.
public enum WhoopPacketType: UInt8, CaseIterable, Sendable {
    case command = 0x23
    case commandResponse = 0x24
    case puffinCommand = 0x25
    case puffinCommandResponse = 0x26
    case realtimeData = 0x28
    case realtimeRawData = 0x2B
    case historicalData = 0x2F
    case event = 0x30
    case metadata = 0x31
    case consoleLogs = 0x32
    case realtimeIMU = 0x33
    case historicalIMU = 0x34
}

/// Bluetooth UUIDs as strings, so this file stays free of CoreBluetooth.
public enum WhoopUUID {
    public static let whoop5Service = "FD4B0001-CCE1-4033-93CE-002D5875F58A"
    public static let commandToStrap = "FD4B0002-CCE1-4033-93CE-002D5875F58A"
    public static let commandFromStrap = "FD4B0003-CCE1-4033-93CE-002D5875F58A"
    public static let eventsFromStrap = "FD4B0004-CCE1-4033-93CE-002D5875F58A"
    public static let dataFromStrap = "FD4B0005-CCE1-4033-93CE-002D5875F58A"
    public static let memfault = "FD4B0007-CCE1-4033-93CE-002D5875F58A"

    public static let heartRateService = "180D"
    public static let heartRateMeasurement = "2A37"
    public static let batteryService = "180F"
    public static let batteryLevel = "2A19"
    public static let deviceInformationService = "180A"
}
