import Foundation

/// One second of the band's own motion and temperature, from its stored history.
///
/// Decoded from the 5.0 history record (type 18), worked out from the user's own band data
/// (21 Dec 2026: 1 440 records with a still / palm-up / shake test):
/// - bytes 33–36: float, movement intensity in g (≈ 0.01 lying still, 1–4 while shaking)
/// - bytes 37–48: three floats, the gravity direction x, y, z in g (length ≈ 1.0 every second;
///   z ≈ 0.96 with the arm flat face-up, flips sign palm-up)
/// - bytes 65–66: unsigned 16-bit, skin temperature in hundredths of °C (31.7–33.2 °C, slow drift)
/// Offsets count from the packet type byte, like the heart-rate fields (time at 7, bpm at 14).
public struct BodySample: Equatable, Sendable {
    public var time: Date
    /// How much the wrist moved in this second, in g.
    public var motion: Double
    /// Which way gravity points for the band, in g.
    public var gravity: (x: Double, y: Double, z: Double)
    /// Skin temperature in °C, nil when the band reports nothing usable.
    public var skinTemperature: Double?
    /// Steps and blood oxygen from the same record. Kept in a file of their own (`BandExtraCodec`).
    public var extra: BandExtra?

    public init(time: Date, motion: Double, gravity: (x: Double, y: Double, z: Double), skinTemperature: Double?) {
        self.time = time
        self.motion = motion
        self.gravity = gravity
        self.skinTemperature = skinTemperature
    }

    public static func == (a: BodySample, b: BodySample) -> Bool {
        a.time == b.time && a.motion == b.motion && a.skinTemperature == b.skinTemperature
            && a.gravity.x == b.gravity.x && a.gravity.y == b.gravity.y && a.gravity.z == b.gravity.z
    }

    /// Arm angle (van Hees et al. 2015): how far the band's face tilts from horizontal, −90…90°.
    public var armAngle: Double {
        let horizontal = (gravity.x * gravity.x + gravity.y * gravity.y).squareRoot()
        return atan2(gravity.z, horizontal) * 180 / .pi
    }
}

public enum BodySampleDecoder {
    static let recordType: UInt8 = 0x12
    static let minimumLength = 67

    public static func decode(_ frame: WhoopFrame) -> BodySample? {
        let payload = frame.payload
        guard frame.packetType == .historicalData, frame.recordType == recordType,
              payload.count >= minimumLength, let seconds = payload.uint32LE(at: 7) else { return nil }
        func float(_ offset: Int) -> Double? {
            guard let bits = payload.uint32LE(at: offset) else { return nil }
            let value = Double(Float(bitPattern: bits))
            return value.isFinite ? value : nil
        }
        guard let motion = float(33), let x = float(37), let y = float(41), let z = float(45),
              (0...16).contains(motion), abs(x) <= 16, abs(y) <= 16, abs(z) <= 16 else { return nil }
        let raw = Double(payload.uint16LE(at: 65) ?? 0) / 100
        var sample = BodySample(time: Date(timeIntervalSince1970: TimeInterval(seconds)), motion: motion,
                                gravity: (x, y, z), skinTemperature: (20...42).contains(raw) ? raw : nil)
        sample.extra = BandExtra.read(payload, time: sample.time)
        return sample
    }
}

/// Body samples on disk: 22 bytes each (time u32, motion + gravity as 4 floats, skin temp in 1/100 °C as
/// Int16, −32768 when missing), little-endian, appended in any order.
public enum BodySampleCodec {
    public static let recordLength = 22

    public static func encode(_ samples: [BodySample]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(samples.count * recordLength)
        for sample in samples {
            out += LittleEndian.bytes(UInt32(max(0, sample.time.timeIntervalSince1970)))
            for value in [sample.motion, sample.gravity.x, sample.gravity.y, sample.gravity.z] {
                out += LittleEndian.bytes(Float(value).bitPattern)
            }
            let temp = sample.skinTemperature.map { Int16(clamping: Int(($0 * 100).rounded())) } ?? Int16.min
            out += LittleEndian.bytes(UInt16(bitPattern: temp))
        }
        return out
    }

    public static func decode(_ bytes: [UInt8]) -> [BodySample] {
        // A day is 86 400 of these and is read often, so no small arrays per record.
        func number(_ offset: Int) -> Double? { bytes.float32LE(at: offset).map { Double($0) } }
        var samples: [BodySample] = []
        samples.reserveCapacity(bytes.count / recordLength)
        var start = 0
        while let seconds = bytes.uint32LE(at: start), let motion = number(start + 4), let x = number(start + 8),
              let y = number(start + 12), let z = number(start + 16), let temp = bytes.int16LE(at: start + 20) {
            samples.append(BodySample(time: Date(timeIntervalSince1970: TimeInterval(seconds)), motion: motion, gravity: (x, y, z),
                                      skinTemperature: temp == Int16.min ? nil : Double(temp) / 100))
            start += recordLength
        }
        return samples
    }

    /// Sorted by time, one sample per second (the later copy wins).
    public static func deduplicated(_ samples: [BodySample]) -> [BodySample] {
        // Almost always the case, and much faster than sorting a whole day.
        if zip(samples, samples.dropFirst()).allSatisfy({ Int($0.time.timeIntervalSince1970) < Int($1.time.timeIntervalSince1970) }) { return samples }
        var bySecond: [Int: BodySample] = [:]
        for sample in samples { bySecond[Int(sample.time.timeIntervalSince1970)] = sample }
        return bySecond.keys.sorted().compactMap { bySecond[$0] }
    }
}

/// Sleep from wrist movement: the "sustained inactivity" method of van Hees et al. (PLoS ONE 2015),
/// the one in the GGIR research package. Every 5 seconds take the arm angle; a stretch of at least
/// 5 minutes in which it never changes by more than 5° between 5-second steps counts as lying still.
/// Combined with heart rate it separates real sleep from lying awake.
public enum MotionSleep {
    public static let epochSeconds = 5.0
    public static let maximumAngleChange = 5.0
    public static let minimumStillMinutes = 5.0

    /// Minute starts (seconds since 1970, divisible by 60) → still or not. Minutes without data are absent.
    public static func stillMinutes(_ samples: [BodySample]) -> [Int: Bool] {
        guard !samples.isEmpty else { return [:] }
        // Average arm angle per 5-second epoch.
        var sums: [Int: (Double, Int)] = [:]
        for sample in samples {
            let epoch = Int((sample.time.timeIntervalSince1970 / epochSeconds).rounded(.down))
            let current = sums[epoch] ?? (0, 0)
            sums[epoch] = (current.0 + sample.armAngle, current.1 + 1)
        }
        let epochs = sums.keys.sorted()
        let angles = epochs.map { sums[$0]!.0 / Double(sums[$0]!.1) }
        // Mark epochs inside long enough runs of small changes (gaps in the data break a run).
        var still = [Bool](repeating: false, count: epochs.count)
        let needed = Int(minimumStillMinutes * 60 / epochSeconds)
        var runStart = 0
        for index in 1...epochs.count {
            let breaks = index == epochs.count
                || epochs[index] - epochs[index - 1] != 1
                || abs(angles[index] - angles[index - 1]) > maximumAngleChange
            guard breaks else { continue }
            if index - runStart >= needed {
                for marked in runStart..<index { still[marked] = true }
            }
            runStart = index
        }
        // A minute is still when most of its epochs are.
        var perMinute: [Int: (still: Int, total: Int)] = [:]
        for (index, epoch) in epochs.enumerated() {
            let minute = Int((Double(epoch) * epochSeconds / 60).rounded(.down)) * 60
            let current = perMinute[minute] ?? (0, 0)
            perMinute[minute] = (current.still + (still[index] ? 1 : 0), current.total + 1)
        }
        return perMinute.mapValues { $0.still * 2 > $0.total }
    }

    /// Median skin temperature (°C) between two times, nil with fewer than 30 minutes of readings.
    public static func skinTemperature(_ samples: [BodySample], from start: Date, to end: Date) -> Double? {
        let values = samples.filter { $0.time >= start && $0.time < end }.compactMap(\.skinTemperature).sorted()
        guard values.count >= 30 * 60 / 2 else { return nil }
        return (values[values.count / 2] * 100).rounded() / 100
    }
}
