import Foundation

/// Breathing rate from heartbeat gaps.
///
/// Big picture: breathing in speeds the heart up a little, breathing out slows it down
/// (respiratory sinus arrhythmia). So the gaps between beats wave up and down at your breathing
/// rate. We find the strongest wave between 9 and 30 breaths a minute.
public enum Breathing {
    /// 0.15 Hz, where the breathing band starts (Task Force 1996). Below it is the slow blood-pressure wave, about 6 a minute.
    static let lowestFrequency = 0.15

    /// Breaths per minute, or nil when there are too few clean gaps.
    /// Works on stretches of about two minutes and returns the median, so a cough or a
    /// turn-over in bed doesn't decide the number.
    public static func rate(intervalsMs: [Double], windowSeconds: Double = 120, maxWindows: Int = 24) -> Double? {
        let clean = HeartRateVariability.clean(intervalsMs)
        guard clean.count >= 60 else { return nil }

        // Split into windows of about two minutes of beats.
        var windows: [[Double]] = []
        var current: [Double] = []
        var elapsed = 0.0
        for gap in clean {
            current.append(gap)
            elapsed += gap / 1000
            if elapsed >= windowSeconds {
                windows.append(current)
                current = []
                elapsed = 0
            }
        }
        guard !windows.isEmpty else { return nil }
        // Spread the work over the night instead of reading every window.
        let step = max(1, windows.count / maxWindows)
        let picked = stride(from: 0, to: windows.count, by: step).map { windows[$0] }
        let rates = picked.compactMap(windowRate)
        return Statistics.percentile(rates, 0.5).map { ($0 * 10).rounded() / 10 }
    }

    /// The breathing rate in one window: resample the gaps 4 times a second, remove the trend,
    /// then look for the strongest frequency between 0.15 and 0.5 Hz.
    static func windowRate(_ gaps: [Double]) -> Double? {
        // Beat times in seconds and the gap that ended at each beat.
        var times: [Double] = []
        var total = 0.0
        for gap in gaps {
            total += gap / 1000
            times.append(total)
        }
        guard let first = times.first, let last = times.last, last - first >= 60 else { return nil }
        let rate = 4.0
        var resampled: [Double] = []
        var index = 0
        var time = first
        while time <= last {
            while index < times.count - 2, times[index + 1] < time { index += 1 }
            let t0 = times[index], t1 = times[index + 1]
            let fraction = t1 > t0 ? (time - t0) / (t1 - t0) : 0
            resampled.append(gaps[index] + (gaps[index + 1] - gaps[index]) * min(max(fraction, 0), 1))
            time += 1 / rate
        }
        // Remove a straight-line trend.
        let count = Double(resampled.count)
        let meanX = (count - 1) / 2
        let meanY = resampled.reduce(0, +) / count
        var top = 0.0, bottom = 0.0
        for (x, y) in resampled.enumerated() {
            top += (Double(x) - meanX) * (y - meanY)
            bottom += (Double(x) - meanX) * (Double(x) - meanX)
        }
        let slope = bottom > 0 ? top / bottom : 0
        let detrended = resampled.enumerated().map { $0.element - meanY - slope * (Double($0.offset) - meanX) }

        // Power at each candidate frequency (a small Fourier transform).
        var powers: [Double] = []
        var frequency = lowestFrequency
        while frequency <= 0.5 + 1e-9 {
            var re = 0.0, im = 0.0
            // The wave turns by the same angle every step, so one sine and cosine per frequency is enough.
            // Working them out for every value was the slowest part of building a day.
            let w = 2 * Double.pi * frequency / rate
            let turnCos = cos(w), turnSin = sin(w)
            var waveCos = 1.0, waveSin = 0.0
            for value in detrended {
                re += value * waveCos
                im -= value * waveSin
                (waveCos, waveSin) = (waveCos * turnCos - waveSin * turnSin, waveSin * turnCos + waveCos * turnSin)
            }
            powers.append(re * re + im * im)
            frequency += 0.005
        }
        // Only a real hump counts. The slow blood-pressure wave spills in at the low end as a slope without a top of its own.
        var best = (frequency: 0.0, power: 0.0)
        for index in powers.indices.dropFirst().dropLast()
        where powers[index] > best.power && powers[index] >= powers[index - 1] && powers[index] >= powers[index + 1] {
            best = (lowestFrequency + 0.005 * Double(index), powers[index])
        }
        // The peak must clearly stand out (random noise rarely beats 5× the average), or there's no clear breathing wave.
        guard let average = Statistics.mean(powers), best.power > 6 * average else { return nil }
        return best.frequency * 60
    }
}

extension HeartRateVariability {
    /// HRV while awake: RMSSD in the calmest five minutes with enough clean beat gaps
    /// (lowest heart rate). Used when there's no recorded sleep to measure HRV in.
    public static func calmest(_ samples: [HeartReading], minimumGaps: Int = 150) -> Double? {
        var windows: [Int: (bpm: [Double], gaps: [Double])] = [:]
        for sample in samples where !sample.rrMs.isEmpty {
            let key = Int(sample.time.timeIntervalSinceReferenceDate / 300)
            windows[key, default: ([], [])].bpm.append(Double(sample.bpm))
            windows[key, default: ([], [])].gaps.append(contentsOf: sample.rrMs.map(Double.init))
        }
        // Calmest first; equally calm: the earliest, so the same day always gives the same number.
        var candidates: [(bpm: Double, key: Int)] = []
        for (key, window) in windows where window.gaps.count >= minimumGaps {
            candidates.append((bpm: Statistics.mean(window.bpm) ?? 999, key: key))
        }
        candidates.sort { $0 < $1 }
        for candidate in candidates {
            let gaps = clean(windows[candidate.key]?.gaps ?? [])
            if gaps.count >= minimumGaps { return rmssd(gaps) }
        }
        return nil
    }
}
