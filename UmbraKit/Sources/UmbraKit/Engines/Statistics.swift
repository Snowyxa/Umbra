import Foundation

/// Your "normal": the average and the usual wobble (standard deviation) over recent days.
public struct Baseline: Equatable, Sendable, Codable {
    public var mean: Double
    public var standardDeviation: Double

    public init(mean: Double, standardDeviation: Double) {
        self.mean = mean
        self.standardDeviation = standardDeviation
    }

    /// Builds a baseline from values. Needs at least two values.
    public init?(values: [Double]) {
        guard values.count >= 2, let mean = Statistics.mean(values), let sd = Statistics.standardDeviation(values) else {
            return nil
        }
        self.init(mean: mean, standardDeviation: sd)
    }

    /// How many "normal wobbles" a value is away from the average. 0 when there is no wobble.
    /// Adding up equal values can leave a wobble of 0.00000000000001: that's rounding, not a difference.
    public func zScore(_ value: Double) -> Double {
        guard standardDeviation > 1e-9 else { return 0 }
        return (value - mean) / standardDeviation
    }
}

extension Array {
    /// The part from `start` up to `end` of a list that is sorted by time. It jumps to both ends instead of looking
    /// at every element: two days of the band is over 100,000 of them.
    func between(_ start: Date, _ end: Date, _ time: (Element) -> Date) -> ArraySlice<Element> {
        func firstIndex(notBefore limit: Date) -> Int {
            var low = 0, high = count
            while low < high {
                let middle = (low + high) / 2
                if time(self[middle]) < limit { low = middle + 1 } else { high = middle }
            }
            return low
        }
        let first = firstIndex(notBefore: start)
        return self[first..<Swift.max(first, firstIndex(notBefore: end))]
    }
}

public enum Statistics {
    public static func mean(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }

    /// Sample standard deviation (divides by n − 1).
    public static func standardDeviation(_ values: [Double]) -> Double? {
        guard values.count >= 2, let mean = mean(values) else { return nil }
        let squares = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
        return (squares / Double(values.count - 1)).squareRoot()
    }

    /// The lowest average of any `window` values in a row.
    public static func lowestRollingMean(_ values: [Double], window: Int) -> Double? {
        guard window > 0, values.count >= window else { return nil }
        var sum = values[0..<window].reduce(0, +)
        var lowest = sum
        for index in window..<values.count {
            sum += values[index] - values[index - window]
            lowest = min(lowest, sum)
        }
        return lowest / Double(window)
    }

    /// The value below which `fraction` of the values fall (0.1 = 10th percentile). Nearest-rank.
    public static func percentile(_ values: [Double], _ fraction: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let index = Int((Double(sorted.count - 1) * clamp(fraction, 0, 1)).rounded())
        return sorted[index]
    }

    public static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}
