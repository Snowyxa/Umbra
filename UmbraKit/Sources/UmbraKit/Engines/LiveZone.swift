import Foundation

/// Live numbers for the Health Monitor: heart-rate zone and HRV from the last beat gaps.
public enum LiveZone {
    /// WHOOP-style zones as a share of your max heart rate:
    /// 0 below 50 %, 1 50–60 %, 2 60–70 %, 3 70–80 %, 4 80–90 %, 5 90 % and up.
    public static func zone(bpm: Double, maxHeartRate: Double) -> Int {
        guard maxHeartRate > 0, bpm > 0 else { return 0 }
        let share = bpm / maxHeartRate
        if share < 0.5 { return 0 }
        return min(5, Int((share - 0.5) / 0.1) + 1)
    }

    /// RMSSD (ms) over the last gaps. Gaps outside 300–2000 ms and jumps over 20 % are skipped
    /// (missed or extra beats). Needs at least 10 clean pairs, otherwise nil.
    public static func rmssd(_ gaps: [Double], last count: Int = 60) -> Double? {
        let recent = gaps.suffix(count).filter { (300...2000).contains($0) }
        guard recent.count > 1 else { return nil }
        var squares: [Double] = []
        for (a, b) in zip(recent, recent.dropFirst()) where abs(b - a) <= 0.2 * a {
            squares.append((b - a) * (b - a))
        }
        guard squares.count >= 10 else { return nil }
        return (squares.reduce(0, +) / Double(squares.count)).squareRoot()
    }
}
